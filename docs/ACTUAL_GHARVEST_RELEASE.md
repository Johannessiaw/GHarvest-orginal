# GHarvest actual app — release contract

This project is the farmer-facing GHarvest application.

## What is real vs standalone

- Marketplace seed catalogue is local demo data when no live marketplace backend is configured.
- Orders created in standalone mode are marked **Payment pending**; the app never claims a payment was verified locally.
- GPS uses the device location service when permission is granted; otherwise the UI explicitly labels the Accra fallback.
The marketplace, profile, transport, and payment APIs can connect to the
FastAPI backend with `GHARVEST_BACKEND_URL`. Android emulators can use
`http://10.0.2.2:8000`.

## Design priorities

Fast first paint, local image assets before network images, clear status
language, and large touch targets for low-literacy users.
