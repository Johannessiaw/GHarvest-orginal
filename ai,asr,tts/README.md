# locat_mobile-ai

Kofi is a Node.js/TypeScript voice-navigation demo with a local conversation
engine, an Express API, a Python speech worker, and a browser test UI.

## Run locally

Install the JavaScript and Python dependencies, then run the backend from this
directory:

```sh
npm install
python3 -m pip install -r requirements-speech.txt
cp .env.example .env
npm run build
npm run dev
```

The unified backend listens on port `3001` by default. The repository root's
`npm run dev:full` starts this hot-reloading backend alongside the frontend on
port `3002`. In Codespaces, `.devcontainer/devcontainer.json` installs
dependencies and starts both services. The browser test UI is available at
`http://localhost:3001/`; microphone access requires localhost or HTTPS.

The Node server starts the Python speech worker automatically. On first startup,
the worker downloads the configured ASR and TTS models from Hugging Face and
caches them outside the repository. The ASR model defaults to
`JOHANNES02/kasaASR-mobile-tiny`; the TTS model defaults to
`Johannes2020/kasaTTS-mobile`. Set `KASA_ASR_REPO` or `KASA_TTS_REPO` to choose
different model IDs. If Python is not on `PATH` as `python3`, set
`PYTHON_EXECUTABLE` to its absolute path.

Set `WARMUP_ON_START=false` to defer downloading/loading models until a speech
request. `GET /health` reports whether the worker is available and whether each
model is loaded.

The conversation engine persists user memory, conversation state, preferences,
aliases, and pronunciation overrides in `data/kofi_state.json`. That directory
is gitignored. Optional knowledge entries can be placed in
`data/kofi_knowledge.json` as an array of `{ "id", "topic", "keywords", "en",
"tw", "crop?" }` records. Call `POST /api/v1/system/reload` after updating
knowledge or model repository IDs to reload state and warm the models without
restarting the HTTP server. The request may include `asr_repo`, `tts_repo`,
`pronunciations`, and `aliases`.

Use `npm start` after `npm run build` to run the compiled server. `npm run lint`
performs a TypeScript check. Run the Python tests with
`python3 -m unittest discover -s tests`.

## API

- `GET /health` — application and speech model status.
- `POST /api/v1/chat` — text conversation and navigation actions; optional
  `synthesize: true` includes WAV audio.
- `POST /api/v1/screen/read` — screen analysis; optional `synthesize: true`
  includes WAV audio.
- `POST /api/v1/tts` — speech synthesis, returning WAV audio.
- `POST /api/v1/voice` — audio transcription, conversation, and WAV response.
- `POST /api/v1/system/reload` — reload `.env`, local knowledge/state, and
  speech models without restarting the HTTP server.
- `GET /ws/live-voice` — WebSocket events for live voice turns; synthesized
  replies are sent sentence by sentence so playback can start before the full
  response has finished generating. Send `synthesize: false` on an `audio_turn`
  to use ASR and conversation without server audio.

Configure browser origins with `CORS_ORIGINS` as a comma-separated list. This
server does not include authentication; expose it only on a trusted network.
