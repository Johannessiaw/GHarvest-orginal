# GHarvest backend

FastAPI service for marketplace listings and orders, transport operations,
weather, profiles, and payments.

## Run locally

Copy `.env.example` to `.env`, then run:

```sh
docker compose up --build
```

The API listens on `http://127.0.0.1:8000`. Check `/health` for service,
database, and integration status. Connect the Flutter app with
`--dart-define=GHARVEST_BACKEND_URL=http://127.0.0.1:8000` on desktop/web.
Android emulators use `http://10.0.2.2:8000`; a physical phone needs the
computer's LAN address.

The same Compose stack starts Kofi's AI, ASR, and TTS service on port `3001`.
It downloads and warms the configured speech models on first startup. The
Flutter app defaults to the Android emulator address `http://10.0.2.2:3001`;
for physical devices or deployments, configure
`--dart-define=GHARVEST_AI_URL=http://<reachable-host>:3001`. Twi (`tw`) is the
default conversation and speech language. The Kofi API has no authentication:
it binds to localhost by default and must not be exposed to the public internet.
For a trusted local network, set `KOFI_BIND_ADDRESS=0.0.0.0` and restrict access
with your firewall or an authenticated HTTPS reverse proxy.

## Marketplace listings

Listings are stored in the backend database and shared through the
produce-listing API. The app can publish listings with crop, category,
description, quantity, price, and collection location.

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
and stale markers disappear within 90 seconds.

## Production rules

- `DEMO_MODE=false` for production.
- Never ship `.env` or API keys inside Flutter.
- Keep `TRANSPORT_ADMIN_TOKEN` server-side and use HTTPS for driver tracking.
- Verify payments through the provider/webhook before marking an order paid.
- Verify actual provider status before claiming live prices, weather, or logistics.

## Verification

Run the automated Python suite with `python -m pytest`.
