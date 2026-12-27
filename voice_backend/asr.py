from __future__ import annotations

import io
import os
import shutil
import subprocess
import tempfile
import threading
from math import gcd

import numpy as np
import soundfile as sf
from faster_whisper import WhisperModel
from scipy.signal import resample_poly


class KasaASREngine:
    def __init__(self, repo_id: str | None = None) -> None:
        self.repo_id = repo_id or os.getenv("KASA_ASR_REPO", "JOHANNES02/kasaASR-mobile-tiny")
        self._lock = threading.Lock()
        self._model: WhisperModel | None = None
        self._ffmpeg_bin = shutil.which("ffmpeg")

    def load(self) -> None:
        if self._model is not None:
            return
        with self._lock:
            if self._model is None:
                self._model = WhisperModel(
                    self.repo_id,
                    device="cpu",
                    compute_type="int8",
                    cpu_threads=min(os.cpu_count() or 4, 8),
                )

    def warmup(self) -> None:
        self.load()
        if self._model is not None:
            segments, _ = self._model.transcribe(np.zeros(16000, dtype=np.float32), beam_size=1)
            list(segments)

    def _to_16k_mono(self, audio_bytes: bytes, filename: str = "audio.wav") -> np.ndarray:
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

        if self._ffmpeg_bin:
            try:
                proc = subprocess.run(
                    [
                        self._ffmpeg_bin, "-hide_banner", "-loglevel", "error",
                        "-i", "pipe:0", "-ac", "1", "-ar", "16000", "-f", "f32le", "pipe:1",
                    ],
                    input=audio_bytes,
                    capture_output=True,
                    timeout=8,
                    check=True,
                )
                if proc.stdout:
                    return np.frombuffer(proc.stdout, dtype=np.float32)
            except Exception:
                pass

        import librosa
        suffix = os.path.splitext(filename)[1] or ".wav"
        with tempfile.NamedTemporaryFile(suffix=suffix, delete=True) as tmp:
            tmp.write(audio_bytes)
            tmp.flush()
            wav, _ = librosa.load(tmp.name, sr=16000, mono=True)
            return wav.astype(np.float32)

    def transcribe(self, audio_bytes: bytes, filename: str = "audio.wav", language: str | None = None) -> str:
        self.load()
        wav = self._to_16k_mono(audio_bytes, filename=filename)
        if len(wav) < 1600:
            return ""
        wav = wav - np.mean(wav)
        peak = float(np.max(np.abs(wav)))
        if peak > 1e-5:
            wav = (wav / peak) * 0.85

        prompt = (
            "GHarvest Ghana farm market: tomato, maize, yam, cassava, plantain, "
            "Techiman, Kumasi, Accra, Kasoa, Akwaaba, me pe se meton, gua, lore, okada, aboboyaa."
        )
        segments, _ = self._model.transcribe(wav, beam_size=1, vad_filter=True, initial_prompt=prompt)
        return " ".join(s.text.strip() for s in segments if s.text.strip()).strip()
