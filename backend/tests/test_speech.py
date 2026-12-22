import base64
import sys
from pathlib import Path

from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import main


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

        voice = client.post(
            "/api/v1/ai/voice",
            headers=headers,
            data={"language": "tw"},
            files={"audio": ("gharvest_voice.wav", b"recorded-audio", "audio/wav")},
        )
        assert voice.status_code == 200
        assert voice.json()["transcript"] == "Meda ase"
        assert voice.json()["detected_language"] == "tw"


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
