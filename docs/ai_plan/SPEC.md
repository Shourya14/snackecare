# SnakeCare AI — Dispatch, Doctor Workspace & Driver App Specification

## 1. Codebase Audit (Existing vs. Missing)

### (A) Ambulance Booking & Dispatch

* **Exists:**
* `backend/app/modules/ambulance_tracking/models.py` & `backend/alembic/versions/20260908_0014_tracking.py`: `DriverRegistration` (`tracking_driver_registrations` with `user_id`, `hospital_id`, `driver_name`, `vehicle_number`, `verification_reference`, `status`, `reviewed_by`) and `TrackingTrip` (`tracking_trips` with `patient_id`, `hospital_id`, `driver_id`, `status`, `pickup_latitude`, `pickup_longitude`, `latitude`, `longitude`, `accuracy_m`, `captured_at`, `received_at`). Partial unique indexes `uq_tracking_active_patient` and `uq_tracking_active_driver` enforce one non-terminal trip per patient/driver (`status NOT IN ('completed','cancelled')`).
* `backend/app/modules/ambulance_tracking/routes.py`: Endpoints `GET /hospitals`, `GET /workspace`, `POST /drivers`, `POST /drivers/{driver_id}/review`, `POST /trips`, `POST /trips/{trip_id}/assign`, `POST /trips/{trip_id}/status`, `POST /trips/{trip_id}/location`.
* `mobile/lib/src/features/ambulance_tracking/tracking_screen.dart`: Shared patient/driver/hospital screen using `flutter_map` (OSM) and `geolocator` (8s GPS push, 10s workspace poll); it explicitly states no ETA is estimated.


* **Missing:**
* Driver availability (`offline | available | busy`) and standalone driver last-known GPS (`latitude`, `longitude`, `accuracy_m`, `captured_at`) when idle/available before a trip starts.
* Offer-based dispatch (`tracking_dispatch_offers`): rank approved, available drivers with GPS <120s old by haversine distance; 45s TTL; lazy expiry/cascade; `offered`, `arrived`, `no_driver` statuses; `needs_dispatcher` escalation.
* REST endpoints for trip history, driver availability/offers/active trip, and straight-line ETA (`distance_km / 30.0`, labelled `"rough estimate, not a routing result"`).
* Dedicated patient booking UI flow integrated with hospital selection/emergency flow.



### (B) Doctor Interface

* **Exists:**
* `backend/app/modules/auth/domain.py` & `models.py`: `UserRole.DOCTOR = "doctor"`, `User` table (currently has `hospital_employee_id` constrained to `role = 'hospital_admin'` via `ck_users_hospital_employee_role` in `20260809_0011_hospital_employee_identity.py`; doctors have no hospital affiliation column).
* `backend/app/modules/medical_passport/models.py`, `service.py`, `routes.py`: `PassportAccessGrant` (`patient_user_id`, `grantee_user_id`, `expires_at`, `revoked_at`), `GET /medical-passports/{patient_id}`, and `POST /clinical-history/{health_id}`.
* `backend/app/modules/hospital_coordination/models.py` & `routes.py`: `HospitalPreAlert` (`hospital_id`, `emergency_id`, `shared_payload`, `status`, `expires_at`, `notice`, `response_note`, `responded_by_user_id`, `responded_at`) and `GET /hospital-coordination/pre-alerts` (currently lacks a doctor hospital binding and pre-alert acknowledgement endpoint).
* `mobile/lib/src/features/auth/presentation/auth_gate.dart` & `mobile/lib/src/features/medical_passport/presentation/clinical_history_screen.dart`: Doctor role home screen renders only two buttons ("System health" and "Patient history and summary", which requires manually typing a `health_id` UUID).


* **Missing:**
* Doctor-to-hospital affiliation (`hospital_id` on `users` or `doctor_hospital_affiliations` / `hospital_staff_assignments` table).
* `doctor_workspace` module with `GET /api/v1/doctor/workspace` and pre-alert acknowledgement; returns doctor/hospital, active `PassportAccessGrant` patients, and hospital `HospitalPreAlert` items.
* Full Flutter Doctor Workspace UI (active patient grants list with one-tap clinical history/passport view, incoming hospital pre-alerts feed with acknowledge action).



### (C) Separate Flutter Driver App (`driver_app/`)

* **Exists:**
* `mobile/lib/src/features/auth/domain/auth_session.dart` & `auth_gate.dart`: `UserRole` enum omits `ambulanceCrew` and `ambulanceDispatcher` (falls back to `UserRole.patient`); driver mode is hidden inside `mobile` behind a `driverPortal` flag on `LoginScreen` using a `patient` account.
* `mobile/pubspec.yaml`: Already pins compatible versions for `flutter_riverpod`, `dio`, `go_router`, `firebase_core`, `firebase_auth`, `flutter_secure_storage`, `geolocator`, `flutter_map`, `latlong2`, `url_launcher`.


* **Missing:**
* Standalone `driver_app/` sharing `/api/v1` and Firebase; supports `ambulance_crew` (and `patient` registration fallback), availability, 5s polling, 45s offer countdown/accept/decline, trip steps, foreground GPS, and OSM map with rough ETA.



---

## 2. Data-Model Changes (Alembic Migration `0015`)

1. **Extend `tracking_driver_registrations` (`DriverRegistration`):**
* `availability`: `VARCHAR(16)`, `NOT NULL`, `server_default='offline'` (`offline | available | busy`).
* `latitude`: `FLOAT`, `NULL`.
* `longitude`: `FLOAT`, `NULL`.
* `accuracy_m`: `FLOAT`, `NULL`.
* `location_captured_at`: `TIMESTAMPTZ`, `NULL`.
* `location_received_at`: `TIMESTAMPTZ`, `NULL`.
* Index `ix_tracking_drivers_hospital_avail` on `(hospital_id, status, availability)`.


2. **Extend `tracking_trips` (`TrackingTrip`):**
* `needs_dispatcher`: `BOOLEAN`, `NOT NULL`, `server_default=false`.
* `cancellation_reason`: `VARCHAR(250)`, `NULL`.
* Update partial unique indexes `uq_tracking_active_patient` and `uq_tracking_active_driver` predicate from `status NOT IN ('completed','cancelled')` to `status NOT IN ('completed','cancelled','no_driver')`.
* Note: `status` (`VARCHAR(24)`) now supports `requested`, `offered`, `assigned`, `en_route`, `arrived`, `onboard`, `completed`, `cancelled`, `no_driver`.


3. **New table `tracking_dispatch_offers` (`DispatchOffer`):**
* `id`: `UUID` PK, `created_at`: `TIMESTAMPTZ`, `updated_at`: `TIMESTAMPTZ`.
* `trip_id`: `UUID` FK -> `tracking_trips.id` (`ON DELETE CASCADE`), `NOT NULL`, indexed.
* `driver_id`: `UUID` FK -> `tracking_driver_registrations.id` (`ON DELETE CASCADE`), `NOT NULL`, indexed.
* `rank`: `INTEGER`, `NOT NULL` (1-based distance rank at dispatch time).
* `distance_km`: `FLOAT`, `NOT NULL`.
* `status`: `VARCHAR(16)`, `NOT NULL` (`pending | accepted | declined | expired | superseded`).
* `expires_at`: `TIMESTAMPTZ`, `NOT NULL`, indexed.
* `responded_at`: `TIMESTAMPTZ`, `NULL`.
* Partial unique index `uq_tracking_offer_pending_trip` on `(trip_id)` where `status = 'pending'`, and `uq_tracking_offer_pending_driver` on `(driver_id)` where `status = 'pending'`.


4. **Extend `users` (`User`) for Doctor Hospital Affiliation:**
* `affiliated_hospital_id`: `UUID` FK -> `hospital_facilities.id` (`ON DELETE SET NULL`), `NULL`, indexed.
* Check constraint `ck_users_affiliated_hospital_role`: `affiliated_hospital_id IS NULL OR role IN ('doctor','ambulance_dispatcher')`.



---

## 3. Ordered Implementation Plan by Step

* **S2 (Backend Models, Migration 0015 & Dispatch Service):**
* `backend/alembic/versions/20261211_0015_dispatch.py`
* `backend/app/modules/auth/models.py` (add `affiliated_hospital_id`)
* `backend/app/modules/ambulance_tracking/models.py` (add `DispatchOffer`, update `DriverRegistration` & `TrackingTrip`)
* `backend/app/modules/ambulance_tracking/service.py` (haversine, straight-line ETA, auto-dispatch ranking, lazy 45s offer expiration & cascade, state transitions, availability sync)


* **S3 (Backend Tracking Routes & Schemas):**
* `backend/app/modules/ambulance_tracking/schemas.py`
* `backend/app/modules/ambulance_tracking/routes.py` (keep all existing endpoints backward-compatible; add new patient/driver/dispatcher endpoints)


* **S4 (Backend `doctor_workspace` Module):**
* `backend/app/modules/doctor_workspace/__init__.py`
* `backend/app/modules/doctor_workspace/schemas.py`
* `backend/app/modules/doctor_workspace/service.py`
* `backend/app/modules/doctor_workspace/routes.py`
* `backend/app/api/router.py` (register `doctor_workspace_router`)


* **S5 (Backend Integration & Unit Tests):**
* `backend/tests/unit/test_dispatch_engine.py`
* `backend/tests/integration/test_dispatch_flow.py`
* `backend/tests/integration/test_doctor_workspace.py`
* Verify `backend/tests/integration/test_tracking.py` passes unchanged.


* **S6 (Flutter Doctor UI in `mobile/`):**
* `mobile/lib/src/features/doctor_workspace/domain/doctor_workspace.dart`
* `mobile/lib/src/features/doctor_workspace/data/doctor_workspace_repository.dart`
* `mobile/lib/src/features/doctor_workspace/presentation/doctor_workspace_screen.dart`
* `mobile/lib/src/features/auth/presentation/auth_gate.dart` (route `UserRole.doctor` to `DoctorWorkspaceScreen`)


* **S7 (Flutter Patient Booking UI in `mobile/`):**
* `mobile/lib/src/features/ambulance_tracking/domain/trip_models.dart`
* `mobile/lib/src/features/ambulance_tracking/data/tracking_repository.dart`
* `mobile/lib/src/features/ambulance_tracking/tracking_screen.dart` (5s polling, active trip + history tabs, `offered`/`arrived`/`no_driver` states, rough ETA banner with disclaimer)
* `mobile/lib/src/features/auth/presentation/auth_gate.dart` (expose booking/tracking in `PatientEmergencyCenter`)


* **S8–S10 (Standalone Flutter Driver App in `driver_app/`):**
* S8: `driver_app/pubspec.yaml`, `driver_app/lib/main.dart`, `driver_app/lib/firebase_options.dart`, `driver_app/lib/src/core/{config,network,security,routing,theme}/` (Firebase -> `/api/v1/auth/session` JWT; accept `ambulance_crew` and `patient` for registration).
* S9: `driver_app/lib/src/features/driver_home/` (registration status, hospital picker, `offline`/`available`/`busy` toggle, 5s poller, foreground GPS updater).
* S10: `driver_app/lib/src/features/dispatch/` (45s offer countdown modal/card with accept/decline, active trip stepper `en_route` -> `arrived` -> `onboard` -> `completed`, `flutter_map` OSM view + rough ETA label).
