import base64
import unittest
from unittest.mock import Mock, patch

import numpy as np

from speech import worker
from speech.asr_engine import KasaASREngine
from speech.tts_engine import KasaTTSEngine


class SpeechWorkerTests(unittest.TestCase):
    def test_transcribe_request_decodes_audio_and_forwards_options(self) -> None:
        engine = Mock()
        engine.transcribe.return_value = "take me to market"
        request = {
            "operation": "transcribe",
            "audio_base64": base64.b64encode(b"audio").decode("ascii"),
            "filename": "turn.wav",
            "language": "en-GH",
        }

        with patch.object(worker, "asr", engine):
            transcript = worker._handle(request)

        self.assertEqual(transcript, "take me to market")
        engine.transcribe.assert_called_once_with(b"audio", "turn.wav", "en-GH")

    def test_audio_metrics_request_returns_decoded_metrics(self) -> None:
        engine = Mock()
        engine.audio_metrics.return_value = {
            "duration_seconds": 1.0,
            "peak": 0.5,
            "rms": 0.2,
        }
        request = {
            "operation": "audio_metrics",
            "audio_base64": base64.b64encode(b"audio").decode("ascii"),
            "filename": "turn.wav",
        }

        with patch.object(worker, "asr", engine):
            metrics = worker._handle(request)

        self.assertEqual(metrics["duration_seconds"], 1.0)
        engine.audio_metrics.assert_called_once_with(b"audio", "turn.wav")

    def test_synthesize_request_encodes_wav_bytes(self) -> None:
        engine = Mock()
        engine.synthesize.return_value = b"RIFF"

        with patch.object(worker, "tts", engine):
            result = worker._handle({"operation": "synthesize", "text": "hello"})

        self.assertEqual(result, base64.b64encode(b"RIFF").decode("ascii"))

    def test_invalid_audio_base64_is_rejected(self) -> None:
        with self.assertRaisesRegex(ValueError, "Invalid base64"):
            worker._handle(
                {"operation": "transcribe", "audio_base64": "not-base64!"}
            )

    def test_reload_operation_reloads_both_requested_models(self) -> None:
        asr_engine = Mock()
        tts_engine = Mock()
        with (
            patch.object(worker, "asr", asr_engine),
            patch.object(worker, "tts", tts_engine),
        ):
            result = worker._handle(
                {
                    "operation": "reload",
                    "asr_repo": "example/asr",
                    "tts_repo": "example/tts",
                }
            )

        asr_engine.reload.assert_called_once_with("example/asr")
        tts_engine.reload.assert_called_once_with("example/tts")
        self.assertIn("asr_loaded", result)


class SpeechEngineTests(unittest.TestCase):
    def test_asr_reload_warms_replacement_before_swapping(self) -> None:
        engine = KasaASREngine()
        previous = Mock()
        replacement = Mock()
        replacement.transcribe.return_value = ([], None)
        engine._model = previous

        with patch("speech.asr_engine.WhisperModel", return_value=replacement):
            engine.reload("example/new-asr")

        self.assertIs(engine._model, replacement)
        self.assertEqual(engine.repo_id, "example/new-asr")
        replacement.transcribe.assert_called_once()

    def test_tts_reload_warms_replacement_before_swapping(self) -> None:
        engine = KasaTTSEngine()
        tokenizer = Mock()
        tokenizer.return_value = {
            "input_ids": np.zeros((1, 2), dtype=np.int64),
            "attention_mask": np.ones((1, 2), dtype=np.int64),
        }
        session = Mock()

        with (
            patch("speech.tts_engine.snapshot_download", return_value="/model"),
            patch("speech.tts_engine.VitsTokenizer.from_pretrained", return_value=tokenizer),
            patch("speech.tts_engine.ort.InferenceSession", return_value=session),
        ):
            engine.reload("example/new-tts")

        self.assertIs(engine._session, session)
        self.assertIs(engine._tokenizer, tokenizer)
        self.assertEqual(engine.repo_id, "example/new-tts")
        session.run.assert_called_once()

    def test_asr_uses_pyav_when_ffmpeg_cannot_decode_audio(self) -> None:
        engine = KasaASREngine()
        engine._decode_ffmpeg = Mock(return_value=None)
        waveform = np.ones(16000, dtype=np.float32)
        with (
            patch("speech.asr_engine.sf.read", side_effect=ValueError("unsupported")),
            patch("speech.asr_engine.decode_audio", return_value=waveform),
        ):
            decoded = engine._to_16k_mono(b"webm", "turn.webm")

        np.testing.assert_array_equal(decoded, waveform)

    def test_asr_maps_ghanaian_english_and_twi_language_hints(self) -> None:
        engine = KasaASREngine()
        engine._model = Mock()
        engine._model.transcribe.return_value = ([], None)
        engine._to_16k_mono = Mock(
            return_value=np.full(16000, 0.2, dtype=np.float32)
        )

        self.assertEqual(engine.transcribe(b"audio", language="en-GH"), "")
        self.assertEqual(engine.transcribe(b"audio", language="tw"), "")

        calls = engine._model.transcribe.call_args_list
        self.assertEqual(calls[0].kwargs["language"], "en")
        self.assertIsNone(calls[1].kwargs["language"])

    def test_tts_preserves_ghanaian_pronunciation_and_numbers(self) -> None:
        normalized = KasaTTSEngine().normalize_text("Market 45")

        self.assertEqual(normalized, "maakɛt aduanan nnum")


if __name__ == "__main__":
    unittest.main()
