# GHarvest Kofi backend

FastAPI service for Kofi voice, text, marketplace tools, logistics discovery, weather, payments and photo-assisted crop guidance.

## Run locally

From this directory, copy `.env.example` to `.env`, then run:

```sh
docker compose up --build
```

The backend listens on `http://127.0.0.1:8000`; check `/health` for model
availability and readiness. Connect Flutter with
`--dart-define=GHARVEST_AI_BACKEND_URL=http://127.0.0.1:8000` on desktop/web.
Android emulators use `http://10.0.2.2:8000`; a physical phone needs the
computer's LAN address.

## Voice path

`POST /api/v1/ai/voice` accepts an audio turn, performs ASR, detects a likely Ghanaian language, continues the user's conversation, executes matching GHarvest tools, and returns a compact spoken response.

For automatic language detection with a GhanaNLP-backed local service, configure:

```text
LANGUAGE_ID_URL=http://127.0.0.1:8001/detect
LANGUAGE_ID_MODEL=ghananlpcommunity/ghana-speech-id
```

The built-in Kasa ASR/TTS models are loaded directly from the Hugging Face
cache when `PREFER_LOCAL_MODELS=true`; no `LOCAL_ASR_URL` or `LOCAL_TTS_URL`
is required. The Docker image includes `kasa_speech.py` and FFmpeg for M4A/AAC
recordings. Docker Compose stores downloaded models under the persistent
`/data/huggingface` volume. External model gateways remain optional.
Twi synthesis preserves the Kasa VITS model's native 16 kHz sample rate and
normalizes common numbers, currency amounts, and GHarvest terms before playback.

On first startup, model files may be downloaded from Hugging Face and the
backend waits for model warmup before becoming ready. Later starts reuse the
persistent cache. Set `KASA_SPEECH_WARMUP=false` in tests or when first-request
loading is preferred. `/health` reports whether the built-in speech module is
available and whether its ASR/TTS sessions are loaded.

## Marketplace listings

Listings are stored in the backend database and shared through the produce-listing API. Configure `GOOGLE_AI_API_KEY` (and optionally `GOOGLE_AI_MODEL`) in `backend/.env` to enable photo-based listing suggestions. Suggestions are editable; the endpoint returns a clear service-unavailable error when Google AI is not configured.

## Live transport tracking

The transport map polls `/api/v1/transport/drivers/nearby` for approved drivers
who are online and whose last GPS update is less than 90 seconds old. Drivers
publish locations from the app's Driver location sharing screen while that
screen is open. The app stores the per-driver bearer token in secure device
storage; the backend stores only its SHA-256 hash. Going offline clears the
stored coordinates.

New driver registrations are pending until an administrator reviews them.
Configure a strong, private `TRANSPORT_ADMIN_TOKEN` in `backend/.env`; never
put this value in Flutter or source control. Use the protected admin endpoint
to review pending details and approve a driver:

```text
GET  /api/v1/transport/admin/drivers
POST /api/v1/transport/admin/drivers/{driver_id}/approve
```

Send the token in the `X-Transport-Admin-Token` header. The app displays the
driver ID after registration. Use HTTPS for deployed instances and configure
the app with the deployed API base URL via `--dart-define=GHarvest_BACKEND_URL=...`.
Location sharing is foreground-only; closing the driver screen stops updates,
and stale markers disappear within 90 seconds. This enables nearby live
locations, not ride dispatch or assigned-trip tracking.

## Production rules

- `DEMO_MODE=false` for production.
- Never ship `.env` or API keys inside Flutter.
- Keep `TRANSPORT_ADMIN_TOKEN` server-side and use HTTPS for driver tracking.
- Treat CC BY-NC datasets as non-commercial unless separately licensed.
- Keep `ghana-speech-eval` out of training.
- Verify payments through the provider/webhook before marking an order paid.
- Verify actual provider status before claiming live prices, weather or logistics.

## Verification from the release environment

The included automated Python suite passes in the release build environment. Flutter/Dart platform execution still requires the Flutter SDK and an actual device/browser audio stack.
