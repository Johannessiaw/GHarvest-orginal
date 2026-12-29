# GHarvest

GHarvest is a React + TypeScript + Vite web application rewritten from the original Flutter project. It provides a Ghanaian farm marketplace, community feed, logistics map, identity verification workflow, and staff operations workspace.

## Features

- **Onboarding & Authentication**: Splash carousel and sign-in flows (guest skip, mobile phone code flow, Google email entry, account creation, and staff console access).
- **Home & Community Feed**: Quick actions, trending produce prices, crop disease outbreak advisories, field update clips, post composer with photo uploads, emoji reactions, and threaded comments.
- **Marketplace**: Landing screen, food & service categories, search & filterable catalog, produce detail with farm trace map, cart with 4.5% GHarvest fee, local checkout (Payment pending), order history, and sell listing form with map pin picker.
- **Transport & Maps**: Interactive OpenStreetMap/Leaflet routing map across Ghana, 9 transport types with fare estimates, GPS pickup with Accra fallback, driver online toggle, and vehicle registration flow.
- **Profile & Verification**: Avatar photo upload, account details, 5-step Ghanaian ID verification submission, device-local demo conversations, and theme/notification/location settings.
- **Staff Workspace**: KPI overview dashboard with 7-day sparkline, Ghana listings map, produce distribution chart, content composers, moderation tools, verification review queue, market buyer/seller assist drafts, and transport registration review.

## Standalone Local Mode

All data (sessions, user directory, listings, cart, orders, posts, notifications, chats, verification submissions, and transport registrations) is persisted in `localStorage`. Real payment charging, live driver dispatch, remote password resets, weather APIs, and the Kofi voice sidecar are not connected in standalone mode.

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

## Android APK

The Android project requires JDK 21 and Android SDK platform/build-tools 35. The APK build downloads the pinned Kasa Twi TTS ONNX model and verifies its SHA-256 before bundling it. Build a debug-signed APK with:

```bash
npm run apk:debug
```

The debug APK is available in the [GHarvest Android Offline Twi TTS testing release](https://github.com/Johannessiaw/GHarvest-orginal/releases/download/gharvest-offline-twi-0f07e16/GHarvest-offline-twi-debug.apk). It is intended for testing and sideloading, not Play Store release. The APK includes the Kasa Twi TTS model and can synthesize Twi offline. The model is copied into app storage on first use, so allow additional storage space for it. The APK is excluded from Git because it exceeds the repository's per-file limit.

To build a local debug-signed APK, run `npm run apk:debug`; the output is `apk/GHarvest-debug.apk`.

Android ASR requests the on-device speech recognizer and does not fall back to online recognition. Offline recognition requires Android 12 or later and an installed offline model for the selected language; Twi availability depends on the device's speech service and is not guaranteed. The Kasa ASR model is not bundled because its CTranslate2 runtime is not supported on Android. A Kasa worker is optional for online Kofi features, but Android voice input remains on-device. The `/kasa-api` default is only a development proxy and is not included in the APK.

## Optional Environment Variables

See `.env.example`:
- `VITE_GHARVEST_STAFF_ID` — overrides the default local staff ID (`GHARVEST-STAFF`).
- `VITE_GHARVEST_STAFF_PASSWORD` — overrides the default local staff password.
- `VITE_GHARVEST_AI_URL` — optional URL for an external Kofi voice service sidecar.
- `VITE_KASA_SPEECH_URL` — optional HTTPS URL for the Kasa ASR/TTS worker used by web builds and as an online Android ASR alternative.
