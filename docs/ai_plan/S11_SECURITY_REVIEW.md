# S11 Security Review & Hardening Report

## Scope

Reviewed the S10 project archive, focusing on backend authentication/session handling, ambulance dispatch authorization, doctor workspace access, patient/driver data exposure, deployment configuration, and standalone driver-app configuration hygiene.

This is a source-code review and targeted hardening pass. It is **not** an external penetration test, production infrastructure audit, or proof of regulatory compliance.

## Findings and changes

| Severity | Finding | Change |
|---|---|---|
| High | Refresh-token rotation was not atomic. Concurrent refresh requests could race, and reuse of an already-rotated token did not revoke its successor. | Refresh consumption now uses a conditional database `UPDATE ... WHERE revoked_at IS NULL AND expires_at > now RETURNING ...`. Reuse of a rotated token revokes the active descendant refresh token and records an audit event. |
| Medium | Driver registration did not enforce the intended account role at the API boundary. | Registration is limited to the documented patient-role fallback. Hospital/doctor/admin accounts receive 403. |
| Medium | Trip creation did not explicitly require a patient account. | Ambulance booking is restricted to patient accounts. |
| Medium | API responses containing patient information, refresh/session details, and precise GPS did not receive a global no-cache policy. | API responses now include `Cache-Control: no-store, max-age=0` and `Pragma: no-cache`. |
| Medium | Staging accepted the development JWT secret and wildcard CORS configuration. | Staging and production now require a non-default JWT secret of at least 32 characters, a Firebase project ID, and no wildcard CORS origin. |
| Low | Firebase ID-token rejection logs included the exception message. | Logs now record the exception type rather than the raw provider exception message; the submitted token is not logged. |
| Low | Driver-app local Android/Firebase configuration files were not covered by `.gitignore`. | Added ignores for `local.properties`, `google-services.json`, `GoogleService-Info.plist`, Dart tool output, and build output. |
| Build correctness | Ambulance routes referenced `Literal` in a FastAPI endpoint annotation without importing it. | Added the missing import so route annotation resolution can succeed. |

## Authorization / IDOR review

The following protections were confirmed by source inspection:

- Trip detail and mutation routes require the patient owner, the assigned approved driver, or an authorized hospital manager.
- Hospital administrators are scoped by `managed_by_user_id`; ambulance dispatchers are scoped by `affiliated_hospital_id`; government administrators are global.
- Manual assignment requires hospital authority, and the dispatch service checks that the driver is approved, available, and registered to the same hospital as the trip.
- Driver offer listing and offer response are scoped to the authenticated user's own driver registration; the service checks that the offer belongs to that driver.
- Driver GPS and availability updates resolve the driver registration from the authenticated user rather than accepting a caller-supplied driver ID.
- Doctor workspace access requires the doctor role. Patient metadata is limited to active, non-revoked grants for that doctor, and pre-alert queries/acknowledgements are scoped to the doctor's affiliated hospital.
- Patient trip creation requires explicit `share_pickup_consent=true` in the request schema.

## Concurrency review

- Refresh-token consumption is now an atomic conditional update, preventing two concurrent requests from consuming the same active token.
- Dispatch acceptance, assignment, expiry, trip transitions, and pre-alert acknowledgement use row-level locks where supported; database partial unique indexes provide additional conflict protection.
- PostgreSQL is the intended production database. SQLite does not provide equivalent row-level `FOR UPDATE` semantics, so production concurrency behaviour must still be verified against PostgreSQL.

## Secret and transport checks

- No service-account JSON, private-key PEM, `.env`, or Firebase Admin private credential file was found in the archive.
- Firebase client API keys in Flutter Firebase options are client configuration, not server private keys. They should still be restricted in the Firebase/Google Cloud console to the intended project and app identifiers.
- The driver app's default API base URL uses HTTPS. The Android manifest does not explicitly enable cleartext traffic.
- `.env` and server `secrets/` directories are ignored by Git.

## Remaining risks / deployment requirements

1. When `FIREBASE_CREDENTIALS_PATH` is not configured, Firebase ID tokens are verified using public certificates. Signature, issuer, audience, and expiry are checked, but Firebase revocation checks are not performed in that path. Production should use Firebase Admin credentials / Application Default Credentials and enable revocation checking before deployment.
2. The driver app still requires real Firebase project configuration, backend URL configuration, Android Gradle scaffolding, and platform signing setup before release.
3. Configure a strict CORS allowlist, HTTPS-only ingress, database backups, secret rotation, rate limiting at the ingress/API gateway, and monitoring/alerting in the deployment environment.
4. A PostgreSQL concurrency test and a full end-to-end security test run remain necessary.
5. No external penetration test, mobile reverse-engineering review, dependency vulnerability scan, or infrastructure/IAM audit was performed.

## Verification actually performed

- `python -m compileall -q app tests` — passed.
- Pydantic settings smoke checks for valid test/staging configuration, weak staging secret rejection, and wildcard staging CORS rejection — passed.
- Source inspection of dispatch, doctor workspace, auth, and driver-app access paths — completed.
- Secret-file scan of the archive — no private service credential files found. Firebase client API-key strings were identified in the Firebase options files and treated as public client configuration.
- Backend pytest suite — **not run successfully**: collection is blocked because `firebase_admin` is not installed in this environment. `aiosqlite` and Ruff are also unavailable, preventing full database-backed tests and linting here.
- Flutter analyze, Flutter tests, and Android build — not run because Flutter/Dart SDKs are unavailable.

Do not interpret static checks as evidence that all tests pass or that the application is production-ready.
