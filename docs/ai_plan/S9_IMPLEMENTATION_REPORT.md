# S9 Implementation Report — Driver Home & Availability

## Scope completed

S9 implements the standalone driver's registration status, hospital selection, availability
control, five-second workspace polling, and foreground GPS publishing in `driver_app/`.

## Files added or changed

- `driver_app/lib/domain/models.dart`
  - Added `HospitalOption` to represent active hospitals returned by the API.
- `driver_app/lib/data/driver_repository.dart`
  - Added authenticated hospital lookup (`GET /api/v1/ambulance-tracking/hospitals`).
  - Added driver registration submission (`POST /api/v1/ambulance-tracking/drivers`).
- `driver_app/lib/features/auth/driver_registration_screen.dart`
  - Added hospital search/selection and registration fields.
  - Shows that registration is pending hospital review and does not grant access.
- `driver_app/lib/features/auth/login_screen.dart`
  - Opens registration after an authenticated account has no driver registration.
  - Retains the approved-driver gate; pending/rejected/revoked registrations do not enter
    the driver workspace.
- `driver_app/lib/features/home/home_screen.dart`
  - Retains five-second polling and online/offline control.
  - Stops foreground GPS when the backend reports Offline and there is no active trip.
- `driver_app/test/driver_repository_test.dart`
  - Added tests for hospital lookup and registration request payloads.
- `driver_app/README.md`
  - Added S9 setup and behavior documentation.

## API contract used

- `GET /api/v1/ambulance-tracking/hospitals?search=...`
- `POST /api/v1/ambulance-tracking/drivers`
- `GET /api/v1/ambulance-tracking/driver/me`
- `PATCH /api/v1/ambulance-tracking/driver/availability`
- `POST /api/v1/ambulance-tracking/driver/location`
- `GET /api/v1/ambulance-tracking/driver/offers`
- `GET /api/v1/ambulance-tracking/driver/active-trip`

## Behavior and safeguards

- Registration uses the existing authenticated session. It does not create a Firebase
  account or bypass backend identity checks.
- The `patient` role is only the contract's registration fallback. It does not itself grant
  driver access; the registration must be approved by the selected hospital.
- Drivers may manually select only `offline` or `available`; `busy` is controlled by the
  backend while a trip is active.
- GPS sharing requires explicit in-app consent and is foreground-only. It validates the
  position and timestamp before sending and reports failed delivery honestly.
- Location updates are sent at a maximum frequency of once every five seconds, within the
  API's three-second rate limit.

## Verification

- Added repository tests for the hospital list endpoint and registration POST body.
- Confirmed the endpoint paths and payload fields against `docs/ai_plan/API_CONTRACT.md`
  and the existing backend routes/schemas.
- Flutter/Dart SDK is not installed in this execution environment. Therefore
  `flutter pub get`, `dart format`, `flutter analyze`, `flutter test`, and Android build
  were not run. No Flutter compilation or test pass is claimed.
