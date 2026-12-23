# Kofi Voice Engineering

## Product behavior

Talk to Kofi currently uses push-to-talk. The user starts a recording, speaks, and stops the recording to submit a turn. When connected, the backend can identify the language, preserve conversation context, perform supported actions, and return a short spoken response.

## Current implementation

The Flutter screen records audio locally and submits it to `/api/v1/ai/voice` when the backend is configured. It displays the transcript and response, then plays the spoken reply. Voice turns require the backend; the text-based assistant's offline fallback is not used by this screen. The screen does not continuously listen after a reply or expose hands-free interruption controls.

A separate continuous voice-loop controller and its tests remain in the repository, but that controller is not wired into the Talk to Kofi screen.

## Language detection and Ghanaian speech data

The backend can use an optional `LANGUAGE_ID_URL` service. The recommended service is a local gateway around `ghananlpcommunity/ghana-speech-id`, a model described by Ghana NLP Community as a language-identification system for 41 Ghanaian and West African languages. The model is ASR-backed and therefore should be treated as a supporting signal, not an infallible classifier.

Recommended data sources are documented in `training/README.md`. The release intentionally does not bundle large third-party audio corpora or weights. Several GhanaNLP datasets are CC BY-NC 4.0, so commercial use requires a compatible licence or separate permission. The `ghana-speech-eval` corpus is held out for evaluation and must not be used for training.

## Realtime upgrade

OpenAI's current Realtime API supports server VAD and Semantic VAD. Semantic VAD can wait longer when speech is trailing off and supports more natural turn-taking; Realtime interruption events can cancel a response while the user begins another turn. This is the architectural target for truly full-duplex, low-latency Kofi.

The present release does not provide a continuous or WebRTC/Realtime voice experience. The current UI is a turn-based HTTP voice flow; full-duplex conversation remains a future upgrade.

## Commercial voice safety

Do not clone an identifiable speaker without explicit voice consent. Do not assume that a publicly downloadable Ghanaian TTS model is commercially licensed. Review every model card and dataset licence before putting it into a commercial deployment.
