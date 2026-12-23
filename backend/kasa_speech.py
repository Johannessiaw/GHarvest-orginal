from __future__ import annotations

import io
import os
import re
import shutil
import subprocess
import tempfile
import threading
from math import gcd

import numpy as np
import onnxruntime as ort
import soundfile as sf
from huggingface_hub import snapshot_download
from scipy.signal import resample_poly
from transformers import AutoProcessor, VitsTokenizer

ASR_REPO = os.getenv("KASA_ASR_REPO", "Johannes2020/kasaASR-mobile")
TTS_REPO = os.getenv("KASA_TTS_REPO", "Johannes2020/kasaTTS-mobile")

_load_lock = threading.Lock()
_asr_processor = None
_asr_sess: ort.InferenceSession | None = None
_tts_tok = None
_tts_sess: ort.InferenceSession | None = None
_FFMPEG_BIN = shutil.which("ffmpeg")


def _build_session_options() -> ort.SessionOptions:
    opts = ort.SessionOptions()
    opts.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    cpu_count = os.cpu_count() or 4
    opts.intra_op_num_threads = min(cpu_count, 8)
    opts.inter_op_num_threads = 1
    opts.execution_mode = ort.ExecutionMode.ORT_SEQUENTIAL
    return opts


def _resolve_repo(repo_id: str) -> str:
    try:
        return snapshot_download(repo_id=repo_id, local_files_only=True)
    except Exception:
        return snapshot_download(repo_id=repo_id)


def _ensure_asr_loaded() -> None:
    global _asr_processor, _asr_sess
    if _asr_sess is not None:
        return
    with _load_lock:
        if _asr_sess is None:
            asr_dir = _resolve_repo(ASR_REPO)
            _asr_processor = AutoProcessor.from_pretrained(asr_dir)
            _asr_sess = ort.InferenceSession(
                os.path.join(asr_dir, "model_quantized.onnx"),
                sess_options=_build_session_options(),
                providers=["CPUExecutionProvider"],
            )


def _ensure_tts_loaded() -> None:
    global _tts_tok, _tts_sess
    if _tts_sess is not None:
        return
    with _load_lock:
        if _tts_sess is None:
            tts_dir = _resolve_repo(TTS_REPO)
            _tts_tok = VitsTokenizer.from_pretrained(tts_dir)
            _tts_sess = ort.InferenceSession(
                os.path.join(tts_dir, "model_quantized.onnx"),
                sess_options=_build_session_options(),
                providers=["CPUExecutionProvider"],
            )


def _ensure_loaded() -> None:
    _ensure_asr_loaded()
    _ensure_tts_loaded()


def model_status() -> dict[str, bool]:
    return {
        "asr_loaded": _asr_sess is not None,
        "tts_loaded": _tts_sess is not None,
    }


def warmup_models() -> None:
    """Pre-load models and run a dummy forward pass so the first user turn is instant."""
    _ensure_loaded()
    if _asr_sess is not None and _asr_processor is not None:
        dummy_wav = np.zeros(16000, dtype=np.float32)
        inp = _asr_processor(dummy_wav, sampling_rate=16000, return_tensors="np")
        _asr_sess.run(
            ["logits"],
            {
                "input_features": inp["input_features"].astype("float32"),
                "attention_mask": inp["attention_mask"].astype("int32"),
            },
        )
    if _tts_sess is not None and _tts_tok is not None:
        tin = _tts_tok(text="akwaaba ", return_tensors="np")
        _tts_sess.run(
            ["waveform"],
            {
                "input_ids": tin["input_ids"].astype("int64"),
                "attention_mask": tin["attention_mask"].astype("int64"),
            },
        )


def _decode_with_ffmpeg(audio_bytes: bytes) -> np.ndarray | None:
    if not _FFMPEG_BIN:
        return None
    try:
        proc = subprocess.run(
            [
                _FFMPEG_BIN,
                "-hide_banner",
                "-loglevel",
                "error",
                "-i",
                "pipe:0",
                "-ac",
                "1",
                "-ar",
                "16000",
                "-f",
                "f32le",
                "pipe:1",
            ],
            input=audio_bytes,
            capture_output=True,
            timeout=8,
            check=True,
        )
        if not proc.stdout:
            return None
        return np.frombuffer(proc.stdout, dtype=np.float32)
    except Exception:
        return None


def _bytes_to_16k_mono(audio_bytes: bytes, filename: str = "audio.wav") -> np.ndarray:
    # Fast path 1: uncompressed WAV / FLAC / OGG via soundfile
    try:
        wav, sr = sf.read(io.BytesIO(audio_bytes), dtype="float32")
        if wav.ndim > 1:
            wav = wav.mean(axis=-1)
        if sr == 16000:
            return wav.astype(np.float32)
        g = gcd(int(sr), 16000)
        return resample_poly(wav, 16000 // g, int(sr) // g).astype(np.float32)
    except Exception:
        pass

    # Fast path 2: M4A / AAC / WebM via in-memory ffmpeg pipe (~15ms, no disk I/O)
    ffmpeg_wav = _decode_with_ffmpeg(audio_bytes)
    if ffmpeg_wav is not None and len(ffmpeg_wav) > 0:
        return ffmpeg_wav

    # Fallback: librosa via temporary file
    import librosa

    suffix = os.path.splitext(filename)[1] or ".wav"
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=True) as tmp:
        tmp.write(audio_bytes)
        tmp.flush()
        wav, _ = librosa.load(tmp.name, sr=16000, mono=True)
        return wav.astype(np.float32)


def _trim_silence(wav: np.ndarray, threshold: float = 0.008) -> np.ndarray:
    """Trim leading and trailing silence so ASR processes fewer frames."""
    if len(wav) < 3200:
        return wav
    idx = np.where(np.abs(wav) > threshold)[0]
    if len(idx) == 0:
        return wav
    pad = 1600  # 100ms padding on each side
    start = max(0, int(idx[0]) - pad)
    end = min(len(wav), int(idx[-1]) + pad)
    return wav[start:end]


def transcribe_audio_bytes(audio_bytes: bytes, filename: str = "audio.wav") -> str:
    """Convert raw audio bytes to transcribed text using local Kasa ONNX ASR."""
    _ensure_asr_loaded()
    wav = _bytes_to_16k_mono(audio_bytes, filename=filename)
    wav = _trim_silence(wav)
    if len(wav) < 800:
        return ""

    inp = _asr_processor(wav, sampling_rate=16000, return_tensors="np")
    logits = _asr_sess.run(
        ["logits"],
        {
            "input_features": inp["input_features"].astype("float32"),
            "attention_mask": inp["attention_mask"].astype("int32"),
        },
    )[0]
    return _asr_processor.batch_decode(np.argmax(logits, axis=-1))[0].strip()


def _split_tts_chunks(text: str) -> list[str]:
    """Split text into clean, short sentences for fast VITS ONNX inference."""
    parts = [p.strip() for p in re.split(r"(?<=[.!?])\s+", text) if p.strip()]
    return parts if parts else [text.strip()]


_TWI_ONES = (
    "hwee",
    "baako",
    "mienu",
    "miɛnsa",
    "ɛnan",
    "enum",
    "nsia",
    "nson",
    "nwɔtwe",
    "nkron",
    "edu",
    "edubaako",
    "edumienu",
    "edumiɛnsa",
    "eduɛnan",
    "edunum",
    "edusia",
    "eduson",
    "eduwɔtwe",
    "edunkron",
)
_TWI_TENS = (
    "",
    "",
    "aduonu",
    "aduasa",
    "aduanan",
    "aduonum",
    "aduosia",
    "aduoson",
    "aduowɔtwe",
    "adwɔtwe",
)


def _twi_number_to_words(number: int) -> str:
    if number < 0:
        return str(number)
    if number < len(_TWI_ONES):
        return _TWI_ONES[number]
    if number < 100:
        remainder = number % 10
        ones = "nnum" if remainder == 5 else _TWI_ONES[remainder]
        return (
            _TWI_TENS[number // 10]
            if remainder == 0
            else f"{_TWI_TENS[number // 10]} {ones}"
        )
    if number < 1000:
        hundreds = number // 100
        remainder = number % 100
        prefix = "ɔha" if hundreds == 1 else f"{_TWI_ONES[hundreds]} ɔha"
        return (
            prefix
            if remainder == 0
            else f"{prefix} ne {_twi_number_to_words(remainder)}"
        )
    if number < 10000:
        thousands = number // 1000
        remainder = number % 1000
        prefix = "apem" if thousands == 1 else f"{_TWI_ONES[thousands]} apem"
        return (
            prefix
            if remainder == 0
            else f"{prefix} ne {_twi_number_to_words(remainder)}"
        )
    return str(number)


def _normalize_twi_numbers(text: str) -> str:
    def replace_number(match: re.Match[str]) -> str:
        number = int(match.group(1))
        if 1900 <= number <= 2099:
            return match.group(0)
        return _twi_number_to_words(number)

    return re.sub(
        r"(?<![\w,.])([0-9]{1,4})(?![\w,]|\.[0-9])",
        replace_number,
        text,
    )


def _normalize_twi_for_vits(text: str) -> str:
    """Prepare Twi text and common GHarvest terms for the Kasa VITS tokenizer."""
    normalized = (text or "").strip().lower()
    normalized = re.sub(
        r"(?<!\w)g[- ]?harvest(?!\w)", "ji harvest", normalized
    )
    normalized = re.sub(
        r"(?<!\w)profiles?(?!\w)",
        lambda match: "profael" + ("s" if match.group(0).endswith("s") else ""),
        normalized,
    )

    def replace_currency(match: re.Match[str]) -> str:
        amount = int(match.group(1).replace(",", ""))
        if amount > 9999:
            return match.group(0)
        spoken_amount = _twi_number_to_words(amount)
        fraction = match.group(2)
        if fraction:
            pesewas = int(fraction.ljust(2, "0"))
            if pesewas:
                return (
                    f"{spoken_amount} sika ne "
                    f"{_twi_number_to_words(pesewas)} pesewa"
                )
        return f"{spoken_amount} sika"

    normalized = re.sub(
        r"(?:GHS|GH¢|₵)\s*([0-9,]+)(?:\.([0-9]{1,2}))?",
        replace_currency,
        normalized,
        flags=re.IGNORECASE,
    )
    normalized = _normalize_twi_numbers(normalized)
    return " ".join(normalized.split())


def synthesize_twi_wav(text: str, speed: float = 1.12) -> bytes:
    """Synthesize Twi speech at the model's native 16 kHz sample rate."""
    del speed
    _ensure_tts_loaded()
    clean = _normalize_twi_for_vits(text)
    if not clean:
        return b""

    chunks = _split_tts_chunks(clean)
    waveforms: list[np.ndarray] = []

    for chunk in chunks:
        tin = _tts_tok(text=chunk + " ", return_tensors="np")
        wav = _tts_sess.run(
            ["waveform"],
            {
                "input_ids": tin["input_ids"].astype("int64"),
                "attention_mask": tin["attention_mask"].astype("int64"),
            },
        )[0].squeeze()
        if wav.ndim == 0:
            continue
        waveforms.append(wav.astype(np.float32))
        # Short 80ms natural pause between sentences
        if len(chunks) > 1:
            waveforms.append(np.zeros(int(16000 * 0.08), dtype=np.float32))

    if not waveforms:
        return b""

    combined = np.concatenate(waveforms)
    buf = io.BytesIO()
    sf.write(buf, combined, samplerate=16000, format="WAV")
    return buf.getvalue()
