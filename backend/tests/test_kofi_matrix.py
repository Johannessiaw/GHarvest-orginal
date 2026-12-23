import asyncio
import os
from pathlib import Path
import sys
os.environ['GHarvest_DB'] = str(Path(__file__).parent / 'matrix_GHarvest.db')
os.environ['OPENAI_API_KEY']=''
os.environ['LOCAL_LLM_URL']=''
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import main
import pytest


def test_intent_matrix():
    cases = {
        'What is the market price of tomatoes?': 'check_price',
        'Find me a buyer for my maize.': 'find_buyer',
        'I need a truck for 20 bags of maize.': 'find_transport',
        'Will it rain in Kumasi today?': 'check_weather',
        'Track my order number 123': 'track_order',
        'Help me list my produce': 'list_produce',
        'Akwaaba Kofi': 'greeting',
    }
    for text, expected in cases.items():
        assert main.intent_for(text) == expected


def test_quantity_and_location_extractors():
    assert main.extract_quantity('move 25 bags of maize') == 25
    assert main.extract_location('weather in Kumasi') == 'Kumasi'
    assert main.extract_locations('move maize from Kumasi to Accra') == ['Kumasi', 'Accra']


def test_twi_and_code_switch_routing():
    assert main.intent_for('Mepɛ sɛ mete ase, what is the price of tomato?') == 'check_price'
    assert main.intent_for('Mepɛ buyer ma me maize') == 'find_buyer'
    assert main.intent_for('Me pɛ sɛ me tɔn me tomato') == 'list_produce'
    assert main.intent_for('Dɛn na tomato boɔ yɛ wɔ gua no so?') == 'check_price'
    assert main.intent_for('Wobɛtumi aboa me wɔ wim tebea ho?') == 'check_weather'


def test_language_detection_heuristics():
    assert main.guess_language_from_transcript('Me pɛ sɛ me tɔn me tomato.', 'en-GH') == 'tw'
    assert main.guess_language_from_transcript('Hello, what is the market price?', 'en-GH') == 'en-GH'


def test_empty_asr_result_is_reported_as_no_speech():
    async def run_transcription():
        async def empty_result(audio, language, filename):
            return {"text": "", "language": language}

        original_local_asr = main.local_asr
        main.local_asr = empty_result
        try:
            with pytest.raises(main.HTTPException) as error:
                await main.transcribe(b"audio", "en-GH", "audio.wav", "wav")
            assert error.value.status_code == 422
            assert "couldn't hear any speech" in error.value.detail
        finally:
            main.local_asr = original_local_asr

    asyncio.run(run_transcription())


def test_builtin_asr_respects_language_hint_and_auto_detect_setting(monkeypatch):
    monkeypatch.setattr(main, "transcribe_audio_bytes", lambda audio, filename: "mi")
    monkeypatch.setattr(main, "AUTO_DETECT_LANGUAGE", True)

    twi_result = asyncio.run(main.local_asr(b"audio", "tw", "audio.wav"))
    assert twi_result["language"] == "tw"

    monkeypatch.setattr(main, "AUTO_DETECT_LANGUAGE", False)
    english_result = asyncio.run(main.local_asr(b"audio", "en-GH", "audio.wav"))
    assert english_result["language"] == "en-GH"


@pytest.mark.skipif(not main.HAS_KASA_SPEECH, reason='Built-in Kasa speech models are unavailable')
def test_builtin_kasa_speech_pipeline():
    async def run_pipeline():
        audio, provider = await main.synthesize(
            'Meda ase',
            'tw',
            provider='local',
        )
        assert provider == 'local_ghana_tts'
        assert audio[:4] == b'RIFF'

        transcript, speech_provider, language = await main.transcribe(
            audio,
            'tw',
            'audio.wav',
            'wav',
        )
        assert transcript
        assert speech_provider == 'local_asr'
        assert language == 'tw'

    asyncio.run(run_pipeline())

