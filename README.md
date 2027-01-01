# GHarvest

GHarvest is a React + TypeScript + Vite web application rewritten from the original Flutter project. It provides a Ghanaian farm marketplace, community feed, logistics map, identity verification workflow, and staff operations workspace.

## Features

- **Onboarding & Authentication**: Splash carousel and sign-in flows (guest skip, mobile phone code flow, Google email entry, account creation, and staff console access).
- **Home & Community**: Quick actions, an auto-advancing produce price card, current crop advisories, member status updates that expire after 24 hours, and staff-authored Community posts with reactions and comments. Statuses and app content remain device-local until a production API is hosted.
- **Marketplace**: Landing screen, food & service categories, search & filterable catalog, produce detail with farm trace map, cart with 4.5% GHarvest fee, local checkout (Payment pending), order history, and sell listing form with map pin picker.
- **Transport & Maps**: Interactive OpenStreetMap/Leaflet routing map across Ghana, 9 transport types with fare estimates, GPS pickup with Accra fallback, driver online toggle, and vehicle registration flow.
- **Profile & Verification**: Avatar photo upload, account details, 5-step Ghanaian ID verification submission, device-local demo conversations, and theme/notification/location settings.
- **Staff Workspace**: KPI overview dashboard with 7-day sparkline, Ghana listings map, produce distribution chart, content composers, moderation tools, verification review queue, market buyer/seller assist drafts, and transport registration review.

## Standalone Local Mode

All data (sessions, user directory, listings, cart, orders, posts, notifications, chats, verification submissions, and transport registrations) is persisted in `localStorage`. Real payment charging, live driver dispatch, remote password resets, weather APIs, and the Kofi voice sidecar are not connected in standalone mode.

The provider-neutral Home and Community API contract is documented in [docs/home-community-api.md](docs/home-community-api.md). The contract defines server-enforced staff posting, shared status updates, media uploads, and 24-hour expiry; it is not connected until the app's production hosting and authentication provider are selected.

## Development

```bash
npm install
npm run dev
```

Build for production:

```bash
npm run build
```

Type-check:

```bash
npm run lint
```

Chrome/web Kasa TTS tries WebGPU and falls back to WASM. The Vite dev and preview servers enable cross-origin isolation for multithreaded WASM; production hosting must also send `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: credentialless` for that fallback to use multiple threads.

## Android APK

The Android project requires JDK 21 and Android SDK platform/build-tools 35. The Android Gradle build downloads the pinned Kasa Twi TTS ONNX model if it is not already present, verifies its SHA-256, and bundles it into the APK. End users do not download a separate TTS pack; the app extracts the bundled model locally on first use. A fresh build machine needs internet access once to fetch the model. Build a debug-signed APK with:

```bash
npm run apk:debug
```

The debug APK is available in the [GHarvest Android Offline Twi TTS testing release](https://github.com/Johannessiaw/GHarvest-orginal/releases/download/gharvest-offline-twi-0f07e16/GHarvest-offline-twi-debug.apk). It is intended for testing and sideloading, not Play Store release. The APK includes the Kasa Twi TTS model and can synthesize Twi offline. The model is copied into app storage on first use, so allow additional storage space for it. The APK is excluded from Git because it exceeds the repository's per-file limit.

To build a local debug-signed APK, run `npm run apk:debug`; the output is `apk/GHarvest-debug.apk`.

The APK supports Android 6.0 (API 23) and later, matching the Capacitor Android minimum. To enable bundled Kasa ASR, add a compatible sherpa-onnx AAR to `android/app/libs/` and `encoder.int8.onnx`, `decoder.int8.onnx`, and `tokens.txt` to `android/app/src/main/assets/kasa-twi-asr/`. The APK copies these assets into app-private storage and loads them locally; these ASR assets are not present in this checkout, so its APK currently supports bundled TTS but not Kasa ASR. The bundled Kasa Twi TTS model works offline; English TTS depends on a compatible voice installed on the device.

## Optional Environment Variables

See `.env.example`:
- `VITE_GHARVEST_STAFF_ID` — overrides the default local staff ID (`GHARVEST-STAFF`).
- `VITE_GHARVEST_STAFF_PASSWORD` — overrides the default local staff password.
- `VITE_GHARVEST_AI_URL` — optional URL for an external Kofi voice service sidecar.
- `VITE_KASA_SPEECH_URL` — optional HTTPS URL for the Kasa ASR/TTS worker used by web builds and as an online Android ASR alternative.
