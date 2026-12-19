import io
import os
import tempfile
import numpy as np
import soundfile as sf
import librosa
import onnxruntime as ort
from huggingface_hub import snapshot_download
from transformers import AutoProcessor, VitsTokenizer

# Automatically downloads & caches your trained models from Hugging Face
ASR_REPO = "Johannes2020/kasaASR-mobile"
TTS_REPO = "Johannes2020/kasaTTS-mobile"

print("Loading Kasa ASR & TTS ONNX models...")
ASR_DIR = snapshot_download(repo_id=ASR_REPO)
TTS_DIR = snapshot_download(repo_id=TTS_REPO)

asr_processor = AutoProcessor.from_pretrained(ASR_DIR)
asr_sess = ort.InferenceSession(
    os.path.join(ASR_DIR, "model_quantized.onnx"),
    providers=["CPUExecutionProvider"],
)

tts_tok = VitsTokenizer.from_pretrained(TTS_DIR)
tts_sess = ort.InferenceSession(
    os.path.join(TTS_DIR, "model_quantized.onnx"),
    providers=["CPUExecutionProvider"],
)
print("Kasa ASR & TTS models loaded successfully.")


def _bytes_to_16k_mono(audio_bytes: bytes, filename: str = "audio.wav") -> np.ndarray:
    """Decodes WAV/FLAC/OGG or M4A/MP3 audio bytes into a 16 kHz mono float32 array."""
    try:
        wav, sr = sf.read(io.BytesIO(audio_bytes), dtype="float32")
        if wav.ndim > 1:
            wav = wav.mean(axis=-1)
        if sr != 16000:
            wav = librosa.resample(wav, orig_sr=sr, target_sr=16000)
        return wav.astype(np.float32)
    except Exception:
        # Fallback for mobile formats like .m4a / .aac / .webm
        suffix = os.path.splitext(filename)[1] or ".wav"
        with tempfile.NamedTemporaryFile(suffix=suffix, delete=True) as tmp:
            tmp.write(audio_bytes)
            tmp.flush()
            wav, _ = librosa.load(tmp.name, sr=16000, mono=True)
            return wav.astype(np.float32)


def transcribe_audio_bytes(audio_bytes: bytes, filename: str = "audio.wav") -> str:
    """Runs Kasa ASR on raw audio bytes and returns the Twi/English transcript."""
    wav = _bytes_to_16k_mono(audio_bytes, filename=filename)
    if len(wav) < 800:
        return ""

    inp = asr_processor(wav, sampling_rate=16000, return_tensors="np")
    logits = asr_sess.run(
        ["logits"],
        {
            "input_features": inp["input_features"].astype("float32"),
            "attention_mask": inp["attention_mask"].astype("int32"),
        },
    )[0]
    text = asr_processor.batch_decode(np.argmax(logits, axis=-1))[0].strip()
    return text


def synthesize_twi_wav(text: str) -> bytes:
    """Runs Kasa TTS on Twi/English text and returns 16 kHz WAV bytes."""
    clean = (text or "").strip().lower()
    if not clean:
        return b""

    tin = tts_tok(text=clean + "     ", return_tensors="np")
    wav = tts_sess.run(
        ["waveform"],
        {
            "input_ids": tin["input_ids"].astype("int64"),
            "attention_mask": tin["attention_mask"].astype("int64"),
        },
    )[0].squeeze()

    buf = io.BytesIO()
    sf.write(buf, wav, samplerate=16000, format="WAV")
    return buf.getvalue()
