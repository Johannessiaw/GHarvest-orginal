import io
import os
import tempfile
import numpy as np
import soundfile as sf
import librosa
import onnxruntime as ort
from huggingface_hub import snapshot_download
from transformers import AutoProcessor, VitsTokenizer

ASR_REPO = "Johannes2020/kasaASR-mobile"
TTS_REPO = "Johannes2020/kasaTTS-mobile"

_asr_processor = None
_asr_sess = None
_tts_tok = None
_tts_sess = None


def _ensure_loaded() -> None:
    global _asr_processor, _asr_sess, _tts_tok, _tts_sess
    if _asr_sess is None:
        asr_dir = snapshot_download(repo_id=ASR_REPO)
        _asr_processor = AutoProcessor.from_pretrained(asr_dir)
        _asr_sess = ort.InferenceSession(
            os.path.join(asr_dir, "model_quantized.onnx"),
            providers=["CPUExecutionProvider"],
        )
    if _tts_sess is None:
        tts_dir = snapshot_download(repo_id=TTS_REPO)
        _tts_tok = VitsTokenizer.from_pretrained(tts_dir)
        _tts_sess = ort.InferenceSession(
            os.path.join(tts_dir, "model_quantized.onnx"),
            providers=["CPUExecutionProvider"],
        )


def _bytes_to_16k_mono(audio_bytes: bytes, filename: str = "audio.wav") -> np.ndarray:
    try:
        wav, sr = sf.read(io.BytesIO(audio_bytes), dtype="float32")
        if wav.ndim > 1:
            wav = wav.mean(axis=-1)
        if sr != 16000:
            wav = librosa.resample(wav, orig_sr=sr, target_sr=16000)
        return wav.astype(np.float32)
    except Exception:
        suffix = os.path.splitext(filename)[1] or ".wav"
        with tempfile.NamedTemporaryFile(suffix=suffix, delete=True) as tmp:
            tmp.write(audio_bytes)
            tmp.flush()
            wav, _ = librosa.load(tmp.name, sr=16000, mono=True)
            return wav.astype(np.float32)


def transcribe_audio_bytes(audio_bytes: bytes, filename: str = "audio.wav") -> str:
    _ensure_loaded()
    wav = _bytes_to_16k_mono(audio_bytes, filename=filename)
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


def synthesize_twi_wav(text: str) -> bytes:
    _ensure_loaded()
    clean = (text or "").strip().lower()
    if not clean:
        return b""
    tin = _tts_tok(text=clean + "     ", return_tensors="np")
    wav = _tts_sess.run(
        ["waveform"],
        {
            "input_ids": tin["input_ids"].astype("int64"),
            "attention_mask": tin["attention_mask"].astype("int64"),
        },
    )[0].squeeze()
    buf = io.BytesIO()
    sf.write(buf, wav, samplerate=16000, format="WAV")
    return buf.getvalue()
