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

The Android project requires JDK 21 and Android SDK platform/build-tools 35. Build a debug-signed APK with:

```bash
npm run apk:debug
```

The APK is written to `apk/GHarvest-debug.apk`. It is intended for testing and sideloading, not Play Store release. Twi ASR/TTS in the installed app requires a reachable Kasa speech worker URL; configure its HTTPS address in the voice assistant settings. The `/kasa-api` default is only a development proxy and is not included in the APK.

Android voice input uses the device's speech-recognition service when the Kasa worker is not configured. English speech output uses the device's text-to-speech voices. For Kasa model-based Twi ASR/TTS, set `VITE_KASA_SPEECH_URL` to a trusted HTTPS worker endpoint when building the APK, or enter that endpoint in Kofi's voice settings. Do not expose the unauthenticated development worker directly to the public internet.

## Optional Environment Variables

See `.env.example`:
- `VITE_GHARVEST_STAFF_ID` — overrides the default local staff ID (`GHARVEST-STAFF`).
- `VITE_GHARVEST_STAFF_PASSWORD` — overrides the default local staff password.
- `VITE_GHARVEST_AI_URL` — optional URL for an external Kofi voice service sidecar.
- `VITE_KASA_SPEECH_URL` — optional HTTPS URL for the Kasa ASR/TTS worker used by installed Android builds.
