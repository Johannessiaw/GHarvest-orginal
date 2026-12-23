import asyncio
import base64
import io
import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import kasa_speech
import main


def test_twi_normalizer_expands_numbers_and_app_terms():
    assert kasa_speech._normalize_twi_for_vits(
        "GHarvest profile has 45 bags."
    ) == "ji harvest profael has aduanan nnum bags."


def test_twi_synthesis_keeps_native_sample_rate(monkeypatch):
    class Tokenizer:
        def __call__(self, **_):
            return {
                "input_ids": np.array([[1]], dtype=np.int64),
                "attention_mask": np.array([[1]], dtype=np.int64),
            }

    class Session:
        def run(self, _outputs, _inputs):
            return [np.sin(np.linspace(0, 1, 1600, dtype=np.float32))[None, :]]

    monkeypatch.setattr(kasa_speech, "_ensure_tts_loaded", lambda: None)
    monkeypatch.setattr(kasa_speech, "_tts_tok", Tokenizer())
    monkeypatch.setattr(kasa_speech, "_tts_sess", Session())

    audio = kasa_speech.synthesize_twi_wav("Meda ase", speed=1.15)

    assert sf.info(io.BytesIO(audio)).samplerate == 16000


def test_tts_and_voice_routes(monkeypatch, tmp_path):
    monkeypatch.setattr(main, "DATABASE_PATH", str(tmp_path / "speech.db"))
    monkeypatch.setattr(main, "KASA_SPEECH_WARMUP", False)
    monkeypatch.setattr(
        main,
        "synthesize_twi_wav",
        lambda text, speed: b"RIFF-test-wave",
    )
    monkeypatch.setattr(
        main,
        "transcribe_audio_bytes",
        lambda audio, filename: "Meda ase",
    )

    with TestClient(main.app) as client:
        headers = {"X-Client-ID": "speech-test-client"}
        tts = client.post(
            "/api/v1/ai/tts",
            headers=headers,
            json={"text": "Meda ase", "language": "tw", "provider": "local"},
        )
        assert tts.status_code == 200
        assert base64.b64decode(tts.json()["audio_base64"]) == b"RIFF-test-wave"
        assert tts.json()["provider"] == "local_ghana_tts"

        voice = client.post(
            "/api/v1/ai/voice",
            headers=headers,
            data={"language": "tw"},
            files={"audio": ("gharvest_voice.wav", b"recorded-audio", "audio/wav")},
        )
        assert voice.status_code == 200
        assert voice.json()["transcript"] == "Meda ase"
        assert voice.json()["detected_language"] == "tw"
        assert voice.json()["speech_provider"] == "local_asr"


def test_health_reports_builtin_kasa_models(monkeypatch):
    monkeypatch.setattr(main, "PREFER_LOCAL_MODELS", True)
    monkeypatch.setattr(main, "LOCAL_ASR_URL", "")
    monkeypatch.setattr(main, "LOCAL_TTS_URL", "")
    monkeypatch.setattr(main, "HAS_KASA_SPEECH", True)
    monkeypatch.setattr(main, "transcribe_audio_bytes", lambda audio, filename: "Meda ase")
    monkeypatch.setattr(main, "synthesize_twi_wav", lambda text, speed: b"RIFF-test-wave")
    monkeypatch.setattr(
        main,
        "kasa_model_status",
        lambda: {"asr_loaded": True, "tts_loaded": True},
    )

    models = asyncio.run(main.health())["models"]

    assert models["local_asr"] is True
    assert models["local_tts"] is True
    assert models["local_asr_gateway"] is False
    assert models["local_tts_gateway"] is False
    assert models["kasa_speech"] == {
        "available": True,
        "asr_loaded": True,
        "tts_loaded": True,
    }


def test_transcribe_rejects_empty_speech(monkeypatch):
    monkeypatch.setattr(main, "HAS_KASA_SPEECH", True)
    monkeypatch.setattr(main, "transcribe_audio_bytes", lambda audio, filename: "")

    from fastapi import HTTPException
    import asyncio

    try:
        asyncio.run(main.transcribe(b"audio", "en-GH", "audio.wav", "wav"))
    except HTTPException as error:
        assert error.status_code == 422
        assert "couldn't hear any speech" in error.detail
    else:
        raise AssertionError("Empty recordings must not be reported as transcribed.")
