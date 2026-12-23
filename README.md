# GHarvest

Farmer-facing Ghana marketplace and logistics app with Kofi voice/AI assistance. This project remains independent from the separate `GHarvest Voice / Kofi` project.

## Core features

Marketplace browsing and selling, cart and order flow, farm/profile verification screens, transport discovery and maps, weather, community/activity tools, local image assets, and a Kofi assistant that can connect to the VoiceGeo backend.

## Connect Kofi

The cleaned package now includes the FastAPI Kofi backend under `backend/`. Run it locally, then launch this app with:

`flutter pub get`

`flutter run --dart-define=GHARVEST_AI_BACKEND_URL=http://YOUR-PC-LAN-IP:8000`

The companion Voice/Kofi project uses the same backend contract. Its documented
command also works with this app:

`flutter run --dart-define=GHarvest_BACKEND_URL=http://YOUR-PC-LAN-IP:8000`

Android emulator: `http://10.0.2.2:8000`.

Without the backend, text-based Kofi guidance falls back to deterministic offline help; push-to-talk voice conversations require the backend. The app never labels offline guidance as live AI data.

## Standalone data policy

The marketplace starts with an initial local catalogue and supports browsing, selling, cart checkout, and durable local order history. In the standalone Flutter flow, choosing a payment method only records it on a local order; it does not request or charge a payment. Orders remain **Payment pending**. Real payment processing requires a connected payment integration.

GPS is real when device permission/service is available. Otherwise the transport map explicitly shows that it is using the Accra fallback.

## Staff access

Staff credentials are no longer hard-coded into the source. Configure `GHARVEST_STAFF_ID` and `GHARVEST_STAFF_PASSWORD` with `--dart-define` for local staff testing. Production staff authentication should be supplied by the real GHarvest identity backend.

The staff workspace is organized into Home, Profile, Market, Transport, and Settings. In standalone mode, staff posts and marketplace moderation changes are stored on the current device; staff-authored produce highlights, outbreak alerts, and community lessons appear in that device's user feed. Cross-user identity review, transport dispatch/live driver tracking, and user password resets require authenticated staff APIs and are not available from local storage.

## Run and build

- On Windows, run `scripts\start_gharvest.cmd`. It starts the Flutter web app even when the optional backend is not configured. Backend features require `backend\.env` and Python.
- To build an installable Android package, run `flutter build apk --release`. The APK is written to `build\app\outputs\flutter-apk\app-release.apk`. APK files can be installed directly on Android.
- For Google Play submission, run `flutter build appbundle --release`; the `.aab` output is for store distribution and is not directly installable like an APK.

## Kofi speech models

The backend uses the built-in Kasa ASR and TTS models from the Hugging Face
cache. `backend/.env` enables local-preferred speech, so the Flutter app does
not need model weights or speech credentials. Device TTS remains a fallback
when the backend is unavailable. The `training\` folder documents datasets
and licensing, not a ready-to-load mobile model.
