# S12 — Final Integration & Deployment Handover

## Purpose and scope

This final step consolidates the delivered SnakeCare AI repository into a handover that a
team member can set up, verify, and assess before a demonstration or controlled pilot. It
does not claim that external services, hospital operations, emergency dispatch, or a
production environment have been provisioned. No clinical or dispatch capability has been
added in this documentation-focused step.

## Repository components

| Component | Location | Responsibility |
|---|---|---|
| FastAPI backend | `backend/` | Authentication, role checks, Medical Passport, reports, snakebite support, hospital coordination, doctor workspace, and hospital-fleet dispatch APIs. |
| Patient/staff Flutter app | `mobile/` | Patient and hospital-facing workflows, Medical Passport, reports, emergency handoff rehearsal, and patient trip booking. |
| Driver Flutter app | `driver_app/` | Separate driver sign-in, registration, availability, offer response, active-trip progress, and foreground GPS. |
| Database migrations | `backend/alembic/` | Versioned PostgreSQL schema changes. |
| Architecture and operations docs | `docs/` | Module descriptions, API contract, architecture decisions, and operational constraints. |

The backend is authoritative for authorization, trip/offer state, and data persistence. Mobile
clients must display server-confirmed state and must not infer that an offer was accepted, a
vehicle was assigned, or a GPS fix was delivered merely because a local action was tapped.

## Local setup

### Requirements

- Python 3.11 or 3.12 (the backend declares `>=3.11,<3.13`).
- PostgreSQL 16 for the intended database behavior.
- Flutter stable compatible with the checked-in lockfiles for either Flutter app.
- Docker Desktop / Docker Engine with the Compose plugin is optional.

### Backend with Docker Compose

1. Copy `.env.example` to `.env`.
2. Replace the development JWT secret with a random secret of at least 32 characters.
3. Set the Firebase project ID used by the client apps. Configure private Firebase Admin credentials separately if production revocation checking is required.
4. Run `docker compose up --build`.
5. Check `http://localhost:8000/api/v1/health`, `http://localhost:8000/api/v1/ready`, and `http://localhost:8000/docs`.

Compose starts PostgreSQL and the API. The private Firebase service-account file is deliberately
not mounted by default; local token verification can use the public-certificate path. For a
production deployment that uses Firebase Admin revocation checks, mount the credential file
read-only into the API container and set `SNAKECARE_FIREBASE_CREDENTIALS_PATH` to that
container path. Never add the credential file to the repository or a client app.

### Backend without Docker

From the repository root (Windows PowerShell activation shown):

```powershell
python -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install -e ".\backend[dev]"
$env:SNAKECARE_DATABASE_URL="postgresql+asyncpg://USER:PASSWORD@localhost:5432/snakecare"
Set-Location backend
alembic upgrade head
uvicorn app.main:app --reload
```

Use a local PostgreSQL database and valid environment configuration. Do not use the sample
credentials for a shared or internet-facing environment.

### Flutter apps

For each app, install dependencies and configure the correct Firebase client project and API
base URL. The main mobile app may need its platform runners generated once as described in
`mobile/README.md`. The driver app Android scaffolding and Firebase Android config steps are
documented in `driver_app/README.md`. For an Android emulator, the host API is commonly
reachable at `http://10.0.2.2:8000`; a physical device needs a reachable development-machine
LAN address or a deployed HTTPS endpoint. Never embed backend service credentials or Gemini
private keys in Flutter.

## Verification commands

Run from the repository root after installing the relevant toolchains:

```bash
# Backend
python -m pip install -e "./backend[dev]"
cd backend
ruff check .
mypy app
pytest
cd ..

# Patient/staff app
cd mobile
flutter pub get
flutter analyze
flutter test
cd ..

# Driver app
cd driver_app
flutter pub get
flutter analyze
flutter test
cd ..
```

Convenience targets `make lint` and `make test` now include both Flutter applications as well
as the backend. The GitHub Actions workflow defines separate backend, mobile, and driver-app
jobs; backend CI uses PostgreSQL 16. A local command being available does not mean it has
passed in another machine or in CI. Record the actual CI run URL and commit when reporting
verification.

## Deployment checklist — complete before a real pilot

- [ ] Use separate Firebase projects and credentials for development, staging, and production.
- [ ] Configure Firebase Admin credentials / ADC and confirm ID-token revocation checks.
- [ ] Generate a unique high-entropy JWT secret; do not reuse the sample value.
- [ ] Set a strict CORS origin allowlist and HTTPS-only ingress.
- [ ] Use managed PostgreSQL with encrypted backups, tested restore procedures, least-privilege credentials, and migration release gates.
- [ ] Configure rate limiting, request-size limits, secret storage/rotation, monitoring, alerting, and centralized redacted logs.
- [ ] Restrict Firebase client API keys to the intended applications and APIs.
- [ ] Complete PostgreSQL-backed concurrency tests for refresh rotation, offer acceptance/expiry, and manual assignment.
- [ ] Run backend lint/type checks/tests and both Flutter analyze/test suites in CI on the release commit.
- [ ] Generate and sign Android/iOS builds using the correct app identifiers and release credentials; verify on physical devices.
- [ ] Validate foreground GPS permission, freshness, battery behavior, network loss, and recovery on supported devices.
- [ ] Conduct a security review of the deployed infrastructure, dependency vulnerabilities, mobile binaries, and access-control paths.
- [ ] Obtain written operational approval from participating hospitals and define staff training, escalation, incident response, and support ownership.
- [ ] Confirm user-facing safety notices, privacy notices, consent, data retention, and deletion procedures with qualified reviewers.

## Product boundaries and known limitations

1. **Not a medical device.** OCR, patient-entered information, automated summaries, and snakebite decision-support content may be incomplete or wrong. Suspected snakebite requires urgent professional medical care.
2. **No emergency-service dispatch integration.** The 112 handoff is a consented rehearsal/manual dialler handoff; it does not connect to ERSS. The hospital-fleet dispatch module is separate and does not dispatch 108/112.
3. **Hospital fleet only.** A trip request is not confirmed until the backend reports `assigned` or a later state. `offered` is not acceptance; `no_driver` requires dispatcher action.
4. **Polling and lazy offer expiry.** The documented dispatch workflow polls for updates and processes offer expiry/cascade during API reads or mutations; it is not a continuously running dispatch worker or push-notification system.
5. **Approximate ETA.** Dispatch ETA is a straight-line estimate, not a road route, traffic prediction, or arrival guarantee.
6. **Foreground GPS.** The driver app's documented location workflow is consented and foreground-only; it is not background fleet tracking.
7. **External dependencies.** Firebase, Gemini, reverse geocoding, maps, and deployment infrastructure require project-specific configuration and availability. Gemini is optional and its key belongs only on the backend.
8. **Security review limits.** The S11 review was source inspection and targeted hardening, not a penetration test, infrastructure/IAM audit, regulatory assessment, or production certification.

## Security handover

Read `S11_SECURITY_REVIEW.md` before deployment. In particular, the public-certificate
Firebase verification path does not perform token revocation checks. Production should use
Firebase Admin credentials / Application Default Credentials and verify revocation behavior.
The repository contains Firebase client configuration, which is not a server private key, but
client API keys still require application/API restrictions.

## S12 changes and verification record

- Added this final integration and deployment handover.
- Linked the handover from the root README.
- Updated `compose.yaml` so the local stack does not require a nonexistent private Firebase
  service-account file to be bind-mounted. Configure a read-only mount explicitly for a
  production Admin SDK deployment.
- Expanded root `make lint` and `make test` targets to include `driver_app/`.
- Verification for this packaging step: repository file review and documentation consistency
  checks; YAML parse and ZIP integrity checks are recorded after packaging.
- Full backend/Flutter execution is environment-dependent and is not represented as passed
  by this handover. Refer to the S11 report for the exact limitations observed in the prior
  environment.

## Final status

The S1–S12 implementation sequence is packaged with a consolidated handover. This means the
planned repository/documentation work is complete; it does **not** mean production deployment,
third-party integration, physical-device validation, external security testing, or hospital
operational approval is complete.
