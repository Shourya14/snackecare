# SnakeCare AI

SnakeCare AI is an extensible emergency-response platform. Modules 1–6 provide the engineering foundation, identity, Medical Passport, medical reports, conservative snakebite decision support, and hospital recommendation. Module 7 adds reviewed hospital operations and an approved antivenom-box QR workflow. Module 8 adds a consented, simulation-only 112 handoff rehearsal and a human-controlled dialler action; ambulance dispatch remains delegated to India's emergency service 112.

## Quick start

Prerequisites: Python 3.11+, PostgreSQL 16+, Flutter 3.24+ (Dart 3.5+), and optionally Docker Desktop.

```bash
cp .env.example .env
docker compose up --build
```

API documentation: `http://localhost:8000/docs`; health: `http://localhost:8000/api/v1/health`; readiness: `http://localhost:8000/api/v1/ready`.

Without Docker:

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate
# macOS/Linux: source .venv/bin/activate
python -m pip install -e "./backend[dev]"
cd backend
alembic upgrade head
uvicorn app.main:app --reload
```

Mobile setup:

```bash
cd mobile
flutter create --platforms=android,ios,web --project-name snakecare_mobile .
flutter pub get
flutter run -d emulator-5554 --dart-define=FIREBASE_ENABLED=true --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

The checked-in FlutterFire client configuration targets the CodeBlooded1 Firebase project. The backend still requires its private Firebase service credential. See [Module 2 documentation](docs/module-02/README.md) for credential, bootstrap-admin, and environment configuration.

Firebase-enabled web build:

```bash
cd mobile
flutter build web --dart-define=FIREBASE_ENABLED=true --dart-define=API_BASE_URL=http://localhost:8000 --dart-define=PUBLIC_APP_URL=http://localhost:8080
```

Optional Module 8 Gemini voice rehearsal (backend only):

```dotenv
SNAKECARE_GEMINI_ENABLED=true
SNAKECARE_GEMINI_API_KEY=replace-with-your-private-key
SNAKECARE_GEMINI_MODEL=gemini-3.6-flash
SNAKECARE_GEMINI_TTS_MODEL=gemini-3.1-flash-tts-preview
SNAKECARE_GEMINI_TTS_VOICE=Kore
SNAKECARE_GEMINI_TTS_TIMEOUT_SECONDS=30
```

Never put the Gemini key in Flutter or commit the root `.env` file. The model only classifies caller-question intent; SnakeCare generates the source-bound answer and no real 112/ERSS connection is made.

Import public Pune hospital identities as explicitly unverified registry data:

```powershell
cd backend
..\.venv\Scripts\python.exe -m app.operations.import_pune_hospitals
```

This public map import does not claim antivenom, beds, emergency services, or
admission availability. Hospital administrators must verify those separately.

Run checks:

```bash
cd backend && ruff check . && mypy app && pytest
cd ../mobile && flutter analyze && flutter test
```

See [Module 8 documentation](docs/module-08/README.md), [architecture](docs/ARCHITECTURE.md), [roadmap](docs/ROADMAP.md), and [contributing guide](CONTRIBUTING.md).

> This software is not a medical device. Medical Passport and emergency data are patient-reported; OCR, automated summaries, and decision-support results may contain errors. Suspected snakebite requires urgent professional medical care.

## Module 9 — Ambulance dispatch, doctor workspace, and driver app

Module 9 adds hospital-fleet ambulance booking and dispatch, a doctor workspace, and a separate Flutter driver application. See [Module 9 operations and architecture](docs/module-09/README.md) for the workflow, state machine, endpoint summary, and operational limits.

### Ambulance dispatch

Patients can request a hospital-fleet vehicle by selecting a hospital and sharing a pickup location with consent. The backend offers the trip to the nearest eligible, approved, available driver whose location is fresh. Offers expire after 45 seconds and cascade to the next eligible driver when declined or expired. Hospital dispatchers and authorized administrators can assign a driver manually.

The patient app polls trip status and provides a persistent option to call 112. SnakeCare's fleet workflow is separate from India's emergency-service dispatch: it does not place or confirm a 112 call. A trip is not assigned until the backend reports `assigned` or a later trip state. If no eligible driver is available, the trip reports `no_driver` and requires dispatcher action.

### Doctor workspace

Doctors can view patients with currently active Medical Passport access grants and incoming pre-alerts for their affiliated hospital. A doctor can acknowledge a pre-alert. Detailed clinical history remains behind the existing Medical Passport access checks; the workspace list is not a substitute for clinical verification.

### Separate driver app

The standalone Flutter driver application lives in `driver_app/`. It uses the same backend and Firebase project as the patient app.

```bash
cd driver_app
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

`10.0.2.2` is the Android emulator address for the host machine. For a physical Android device, use the development machine's reachable LAN IP. For web development, use `http://localhost:8000` when the backend runs locally.

The backend must be running and migrated before signing in. Driver registration must be approved by the hospital before the driver can go online or receive offers. Configure the driver's Firebase client options for the same Firebase project used by the main mobile app; never place backend service-account credentials in the Flutter application.

Run the driver app checks:

```bash
cd driver_app
flutter analyze
flutter test
```

## Final integration and release readiness

The final handover checklist, component boundaries, environment setup, verification
commands, and known limitations are documented in
[S12 final integration & deployment handover](docs/ai_plan/S12_FINAL_INTEGRATION.md).
This repository is a student-project implementation, not a production-certified emergency
service or medical device. Review the security report and complete the listed environment,
PostgreSQL, Firebase, mobile-device, and operational checks before any real-world pilot.

The top-level `make lint` and `make test` targets include the backend, patient mobile app,
and separate driver app. They require Python development dependencies and the Flutter SDK.


## Android release builds

See [ANDROID_RELEASE_SETUP.md](ANDROID_RELEASE_SETUP.md) for Firebase app registration, protected release signing, verification, and Patient/Driver APK build instructions. Production startup applies database migrations only; it does not seed review/demo hospital or authority records.
