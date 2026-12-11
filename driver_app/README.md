# SnakeCare Driver

The driver application is a separate Flutter app that authenticates with the existing
SnakeCare Firebase project and calls the same backend as the patient mobile app.

## Requirements

- Flutter SDK compatible with the version used by the main `mobile/` app.
- Access to the SnakeCare backend API.
- Firebase Android configuration for the existing Firebase project.

## Firebase setup

The driver app has its own Android application ID (`com.snakecare.driver`). Register this package as a separate Android app in the existing Firebase project, enable the required Authentication providers, then generate driver-specific FlutterFire options and replace `lib/firebase_options.dart`. Do not copy the patient app's Android Firebase options: its Firebase app ID is registered for the patient package, not this driver package.

If using the Google Services Gradle plugin or Firebase Messaging setup that requires native resources, place the driver app's own `google-services.json` at `android/app/google-services.json`. This private project configuration is not included in the repository.

Firebase is disabled unless the release build explicitly sets `--dart-define=FIREBASE_ENABLED=true`. Do not enable it until driver-specific Firebase options have been generated and verified.

## Android project scaffolding

The Android Gradle project files, manifest, launcher icon and `MainActivity` are included. The release build helper generates missing Gradle wrapper files in a temporary Flutter project, without overwriting this app's configuration. Flutter creates the machine-specific `local.properties` file when dependencies are resolved.

## Configure the API URL

The default API base URL is configured in `driver_app/lib/core/config.dart`.
Override it at build/run time with a Dart define:

```bash
cd driver_app
flutter pub get
flutter run --dart-define=API_BASE_URL=https://your-api.example.com
```

For a local Android emulator, use the host machine address reachable from the emulator
(for example, `http://10.0.2.2:8000`) rather than `localhost`.

## S8 foundation layout

- `lib/src/core/config/`: API and feature configuration.
- `lib/src/core/network/`: Dio client, bearer-token interceptor and Firebase session exchange.
- `lib/src/core/security/`: encrypted secure token storage.
- `lib/src/core/routing/`: shared route paths and session redirect policy.
- `lib/src/core/theme/`: shared Material theme.

The session exchange accepts backend roles `ambulance_crew` and `patient` (the latter is a
hospital-managed registration fallback). Other roles are denied access to the driver app.
A patient fallback does not grant driver permissions or allow going online.

## Run checks

```bash
cd driver_app
flutter pub get
flutter analyze
flutter test
```

## Android permissions

The Android manifest declares Internet access, coarse/fine location, foreground service,
foreground-service location, and notification permissions. Location is requested only
after the driver explicitly consents in the app. GPS publishing is foreground-only and
stops when the driver goes Offline or leaves the home screen.

The app does not implement background tracking. Do not describe a trip as dispatched or
confirmed unless the backend trip status is `assigned` or later. ETA values are straight-line
estimates and are not routing results.

## S9 driver registration and availability

- A signed-in `ambulance_crew` account, or the explicitly permitted `patient` registration
  fallback, can submit a hospital driver registration from the app when no registration
  exists. The form loads active hospitals from `GET /api/v1/ambulance-tracking/hospitals`
  and submits to `POST /api/v1/ambulance-tracking/drivers`.
- Registration fields are driver name, vehicle number, hospital, and hospital
  employee/verification reference. A submitted registration remains `pending`; the app
  does not grant driver access until the hospital approves it.
- Approved drivers see their hospital and registration details, and can switch between
  `offline` and `available`. The backend controls `busy` while a trip is active.
- The home screen polls profile, offers, and active-trip state every five seconds.
- GPS publishing requires explicit consent, runs only while the driver app is in the
  foreground and the driver is available or handling an active trip, validates coordinates
  and fix age, and posts no faster than every five seconds. GPS is stopped when offline or
  when the home screen is disposed. The backend remains authoritative for freshness.


## S10 driver dispatch and trip workflow

- `lib/src/features/dispatch/offer_card.dart` renders the current pending offer and accepts/declines it through the backend. The 45-second countdown is initialized from the API's `seconds_remaining` value and counts down locally from that server-provided value; the phone wall clock and `expires_at` are not used to decide whether the offer is still actionable. If the server omits `seconds_remaining`, accepting is disabled until a valid server value arrives.
- HTTP `409`/`410` responses are treated as stale/already-resolved offers and trigger a refresh. The backend remains authoritative for acceptance and expiry.
- `lib/src/features/dispatch/active_trip_screen.dart` displays the server trip status and progress (`en_route` → `arrived` → `onboard` → `completed`), polls the active trip every five seconds, and submits each transition to the backend. It does not let the driver cancel a trip because the API contract reserves cancellation for the patient or authorized hospital/dispatch roles.
- The OpenStreetMap view includes attribution and shows the server pickup point plus the latest driver GPS when available. The rough ETA is explicitly labelled as a straight-line estimate, not a routing result. System map navigation is a separate handoff and is not represented as turn-by-turn routing inside SnakeCare.

## Release build

See the repository-level `ANDROID_RELEASE_SETUP.md` for Firebase registration, release keystore setup, tests and signed APK build commands. Release builds require owner-controlled `SNAKECARE_RELEASE_*` environment variables and never use debug signing.
