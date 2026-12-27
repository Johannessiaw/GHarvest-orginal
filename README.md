# GHarvest

Farmer-facing Ghana marketplace and logistics app.

## Core features

Marketplace browsing and selling, cart and order flow, farm/profile verification,
transport discovery and maps, weather, community/activity tools, and local image
assets.

## Standalone data policy

The marketplace starts with an initial local catalogue and supports browsing,
selling, cart checkout, and durable local order history. In the standalone
Flutter flow, choosing a payment method only records it on a local order; it
does not request or charge a payment. Orders remain **Payment pending**. Real
payment processing requires a connected payment integration.

GPS is real when device permission/service is available. Otherwise the transport
map explicitly shows that it is using the Accra fallback.

## Staff access

Staff credentials are not hard-coded into the source. Configure
`GHARVEST_STAFF_ID` and `GHARVEST_STAFF_PASSWORD` with `--dart-define` for local
staff testing. Production staff authentication should be supplied by the real
GHarvest identity backend.

The staff workspace is organized into Home, Profile, Market, Transport, and
Settings. In standalone mode, staff posts and marketplace moderation changes
are stored on the current device; staff-authored produce highlights, outbreak
alerts, and community lessons appear in that device's user feed. Cross-user
identity review, transport dispatch/live driver tracking, and user password
resets require authenticated staff APIs and are not available from local
storage.

## Run and build

- On Windows, run `scripts\start_gharvest.cmd`. It starts the Flutter web app
  even when the optional backend is not configured.
- To build an installable Android package, run `flutter build apk --release`.
  The APK is written to `build\app\outputs\flutter-apk\app-release.apk`.
- For Google Play submission, run `flutter build appbundle --release`; the
  `.aab` output is for store distribution and is not directly installable like
  an APK.

## Backend

The FastAPI service provides marketplace, order, transport, weather, and
payment endpoints. See [backend/README.md](./backend/README.md) for setup and
configuration.

The Kofi Twi-first AI, ASR, and TTS service is also included in the backend
Compose stack. Start it with `docker compose up --build` from `backend/`.
Android emulators use the default AI URL; for a physical device or deployment,
set `GHARVEST_AI_URL` at Flutter build time to the reachable service URL ending
in port `3001`, for example
`--dart-define=GHARVEST_AI_URL=http://192.168.1.20:3001`. Do not use the web
test UI; the native Flutter app includes text chat, microphone capture, and
spoken Twi replies. The unauthenticated Kofi API binds to localhost by default;
do not expose it directly to the public internet.
