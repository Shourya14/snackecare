# S10 Implementation Report — Driver Offer & Trip Workflow

## Scope

Implemented the S10 driver dispatch experience in the standalone `driver_app/`, following `docs/ai_plan/SPEC.md` and the dispatch API contract in `docs/ai_plan/API_CONTRACT.md`.

## Changes

- Added `driver_app/lib/src/features/dispatch/offer_card.dart` as the S10 offer UI module and wired the driver home screen to it.
- Offer countdown now starts from the API-provided `seconds_remaining` field and counts down from that server snapshot. It does not compare `expires_at` with the phone's wall clock. If `seconds_remaining` is absent, the accept action remains disabled until the server supplies it.
- Accept and decline use the existing backend repository methods. HTTP 409/410 responses show an expired/resolved message and refresh the offer list; the backend remains authoritative for the final decision.
- Added `driver_app/lib/src/features/dispatch/active_trip_screen.dart` and wired it from driver home.
- Active trip UI shows server status and the `en_route` → `arrived` → `onboard` → `completed` progress sequence, submits each transition to the backend, and refreshes server trip state every five seconds while open.
- Added the latest driver GPS marker when coordinates are available, while retaining the pickup marker and OpenStreetMap attribution.
- Kept the rough ETA disclaimer (`rough estimate, not a routing result`) visible. System map navigation is an external handoff, not an in-app routing result.
- The UI explicitly states that this is a hospital-fleet workflow and is not connected to 108/112 dispatch. Driver-side trip cancellation remains unavailable because the API contract reserves cancellation for the patient or authorized hospital/dispatch roles. When the patient is onboard, hospital destination coordinates are not present in the current `TripView`, so the app does not incorrectly hand off navigation to the pickup point.
- Legacy import paths under `lib/features/offers/` and `lib/features/trip/` remain as compatibility exports.

## Tests added/updated

- Offer accept success.
- Offer decline success.
- Expired/taken offer 409/410 refresh handling.
- Server-provided countdown takes precedence over a deliberately incorrect device wall clock.
- Missing server expiry disables accept.
- Server expiry at zero disables accept even if the local `expires_at` timestamp is in the future.
- Model parsing of `seconds_remaining` and ETA disclaimer.

## Verification

- Archive extraction and source-file presence: checked.
- Flutter/Dart analyzer and widget tests: **not run** because Flutter and Dart SDKs are not installed in this environment.
- Android build: **not run**; Android Gradle scaffolding and Firebase Android configuration are still required as documented in `driver_app/README.md`.

No Flutter test or build is claimed as passed.
