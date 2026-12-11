# SnakeCare AI — Dispatch, Tracking & Doctor Workspace API Contract

Base prefix: `/api/v1`

Auth header: `Authorization: Bearer <access_token>` (backend JWT from `/api/v1/auth/session`).

All timestamps are ISO-8601 UTC strings. All UUIDs are lowercase strings.

---

## 1. Trip Status State Machine

Terminal statuses: `completed`, `cancelled`, `no_driver`.

Active (non-terminal) statuses: `requested`, `offered`, `assigned`, `en_route`, `arrived`, `onboard`.

| From Status | To Status | Allowed Actors | Side Effects & Rules |
| --- | --- | --- | --- |
| *(new)* | `offered` | System (on `POST /trips`) | Created when >=1 eligible driver exists; creates `pending` offer (TTL 45s) for nearest driver. |
| *(new)* | `no_driver` | System (on `POST /trips`) | Created when 0 eligible drivers exist; sets `needs_dispatcher = true`. |
| `offered` | `offered` | System (lazy expiry / decline) | Current offer marked `expired`/`declined`; next ranked eligible driver gets new `pending` offer (TTL 45s). |
| `offered` | `assigned` | Offered Driver (`POST /offers/{id}/accept`) | Offer `accepted`; `trip.driver_id` set; `driver.availability = "busy"`; `needs_dispatcher = false`. |
| `offered` | `no_driver` | System (lazy expiry / decline) | All eligible drivers exhausted; `needs_dispatcher = true`. |
| `requested` / `offered` / `no_driver` | `assigned` | `hospital_admin` (managing hospital), `government_admin`, `ambulance_dispatcher` (affiliated hospital) | Manual `POST /trips/{id}/assign`. Supersedes any `pending` offer; sets `driver.availability = "busy"`, `needs_dispatcher = false`. |
| `assigned` | `en_route` | Assigned Driver | Driver starts driving to patient pickup. |
| `en_route` | `arrived` | Assigned Driver | Driver reached pickup point. |
| `arrived` | `onboard` | Assigned Driver | Patient loaded into ambulance. |
| `assigned` / `en_route` / `arrived` | `onboard` | Assigned Driver | Backward-compatible direct transition (`en_route` -> `onboard`) remains valid. |
| `onboard` | `completed` | Assigned Driver | Scrubs GPS fields on trip; sets `driver.availability = "available"`. |
| `requested` / `offered` / `assigned` / `en_route` / `arrived` / `no_driver` | `cancelled` | Patient (owner), `hospital_admin`, `government_admin`, `ambulance_dispatcher` | Supersedes `pending` offer; scrubs GPS fields; if driver assigned, sets `driver.availability = "available"`. |

---

## 2. Offer Lifecycle & Lazy Expiration

1. **Eligibility Criteria (evaluated at trip creation and each cascade step):**
* `DriverRegistration.hospital_id == trip.hospital_id`
* `DriverRegistration.status == "approved"`
* `DriverRegistration.availability == "available"`
* `DriverRegistration.user_id != trip.patient_id`
* Driver has no active trip and no `pending` offer
* `DriverRegistration.location_captured_at` is non-null and `(now - location_captured_at) < 120` seconds.


2. **Ranking:** Eligible drivers sorted ascending by haversine distance (`km`) between driver `(latitude, longitude)` and `(trip.pickup_latitude, trip.pickup_longitude)`, tie-broken by `DriverRegistration.id`.
3. **Offer Creation:** Nearest driver receives `DispatchOffer` with `status = "pending"`, `expires_at = now + 45s`. Trip status becomes `offered`.
4. **Lazy Expiration (No Background Workers):** Every read or mutation on `/ambulance-tracking/*` runs `process_expired_offers(session)` before querying/mutating:
* Finds all `DispatchOffer` with `status == "pending"` and `expires_at <= now`.
* Marks each `status = "expired"`, `responded_at = now`.
* Re-evaluates eligible drivers for that trip (excluding drivers who already had an offer for `trip_id`).
* If an eligible driver exists, creates the next `pending` offer (`expires_at = now + 45s`).
* Otherwise, sets `trip.status = "no_driver"` and `trip.needs_dispatcher = true`.


5. **Driver Decline:** `POST /ambulance-tracking/offers/{offer_id}/decline` marks the offer `declined` and immediately triggers step 4 cascade for that trip.

---

## 3. Shared JSON Object Shapes

### `EtaEstimate` (nullable; present only when both ambulance/driver coords and target coords exist)

```json
{
  "distance_km": 4.2,
  "estimated_minutes": 9,
  "formula": "straight_line_30kmh",
  "disclaimer": "rough estimate, not a routing result"
}

```

Calculation: `estimated_minutes = max(1, round((distance_km / 30.0) * 60))`.

Target coordinates: `(pickup_latitude, pickup_longitude)` during `offered | assigned | en_route | arrived`; `(hospital.latitude, hospital.longitude)` during `onboard`; `null` otherwise.

### `TripView`

```json
{
  "id": "uuid",
  "hospital_id": "uuid",
  "hospital_name": "City General Hospital",
  "driver_id": "uuid|null",
  "status": "requested|offered|assigned|en_route|arrived|onboard|completed|cancelled|no_driver",
  "needs_dispatcher": false,
  "pickup_latitude": 18.5204,
  "pickup_longitude": 73.8567,
  "latitude": 18.5250,
  "longitude": 73.8590,
  "accuracy_m": 12.5,
  "captured_at": "2026-12-10T16:30:00Z",
  "received_at": "2026-12-10T16:30:01Z",
  "created_at": "2026-12-10T16:28:00Z",
  "is_patient": true,
  "is_driver": false,
  "driver_name": "Ramesh Patil",
  "vehicle_number": "MH12AB1234",
  "location_stale": false,
  "eta": {
    "distance_km": 0.56,
    "estimated_minutes": 1,
    "formula": "straight_line_30kmh",
    "disclaimer": "rough estimate, not a routing result"
  },
  "active_offer": {
    "id": "uuid",
    "driver_name": "Ramesh Patil",
    "vehicle_number": "MH12AB1234",
    "distance_km": 1.4,
    "expires_at": "2026-12-10T16:28:45Z",
    "seconds_remaining": 32
  },
  "safety_notice": "SnakeCare registered hospital fleet only — not connected to 108/112 dispatch."
}

```

### `DriverProfileView`

```json
{
  "id": "uuid",
  "user_id": "uuid",
  "hospital_id": "uuid",
  "hospital_name": "City General Hospital",
  "driver_name": "Ramesh Patil",
  "vehicle_number": "MH12AB1234",
  "status": "pending|approved|rejected|revoked",
  "verification_reference": "EMP-402",
  "availability": "offline|available|busy",
  "latitude": 18.5250,
  "longitude": 73.8590,
  "accuracy_m": 10.0,
  "location_captured_at": "2026-12-10T16:30:00Z",
  "location_fresh": true
}

```

### `DispatchOfferView`

```json
{
  "id": "uuid",
  "trip_id": "uuid",
  "hospital_id": "uuid",
  "hospital_name": "City General Hospital",
  "status": "pending|accepted|declined|expired|superseded",
  "pickup_latitude": 18.5204,
  "pickup_longitude": 73.8567,
  "distance_km": 1.4,
  "eta": {
    "distance_km": 1.4,
    "estimated_minutes": 3,
    "formula": "straight_line_30kmh",
    "disclaimer": "rough estimate, not a routing result"
  },
  "expires_at": "2026-12-10T16:28:45Z",
  "seconds_remaining": 32,
  "created_at": "2026-12-10T16:28:00Z"
}

```

---

## 4. New & Changed Endpoints

### A. Ambulance Tracking & Dispatch (`/api/v1/ambulance-tracking`)

1. **`GET /ambulance-tracking/workspace`** *(CHANGED — backward-compatible)*
* **Roles:** Any authenticated user.
* **Behavior:** Runs lazy offer expiration first. Returns existing keys (`registration`, `managed_hospitals`, `registrations`, `trips`) plus `offers` (`list[DispatchOfferView]` for current driver).


2. **`POST /ambulance-tracking/trips`** *(CHANGED — backward-compatible)*
* **Roles:** Any authenticated user (patient).
* **Request:** `{"hospital_id": "uuid", "latitude": 18.52, "longitude": 73.85, "share_pickup_consent": true}`
* **Response (`201`):** `TripView` (`status` is `"offered"` if a driver was matched, or `"no_driver"` with `needs_dispatcher: true` if none eligible).
* **Errors:** `404` hospital inactive/unmanaged, `409` active trip already exists for patient, `422` validation error.


3. **`GET /ambulance-tracking/trips`** *(NEW)*
* **Roles:** Any authenticated user.
* **Query:** `scope: "active" | "history" | "all" = "all"`, `limit: int = 50` (1..100).
* **Response (`200`):** `list[TripView]` (for patient: own trips; for driver: assigned trips; for hospital_admin/dispatcher/government_admin: managed/affiliated hospital trips).


4. **`GET /ambulance-tracking/trips/{trip_id}`** *(NEW)*
* **Roles:** Patient owner, assigned driver, or hospital authority/dispatcher.
* **Response (`200`):** `TripView`.
* **Errors:** `403` not authorized for trip, `404` trip not found.


5. **`POST /ambulance-tracking/trips/{trip_id}/assign`** *(CHANGED — allows dispatcher & `offered`/`no_driver`)*
* **Roles:** `hospital_admin` (managing hospital), `government_admin`, `ambulance_dispatcher` (affiliated hospital).
* **Request:** `{"driver_id": "uuid"}`
* **Response (`200`):** `TripView` (`status: "assigned"`, `needs_dispatcher: false`).
* **Errors:** `403` unauthorized, `404` trip not found, `409` trip not in `requested|offered|no_driver` or driver not approved/available for this hospital.


6. **`POST /ambulance-tracking/trips/{trip_id}/status`** *(CHANGED — adds `arrived`)*
* **Roles:** Assigned approved driver (`en_route`, `arrived`, `onboard`, `completed`); patient or hospital manager/dispatcher (`cancelled`).
* **Request:** `{"status": "en_route" | "arrived" | "onboard" | "completed" | "cancelled", "cancellation_reason": "optional string <= 250 chars"}`
* **Response (`200`):** `TripView`.
* **Errors:** `403` forbidden actor, `409` invalid transition or terminal trip.


7. **`POST /ambulance-tracking/trips/{trip_id}/location`** *(CHANGED — allows `arrived`)*
* **Roles:** Assigned approved driver.
* **Request:** `{"latitude": 18.52, "longitude": 73.85, "accuracy_m": 10.0, "captured_at": "2026-12-10T16:30:00Z"}`
* **Response (`200`):** `TripView`.
* **Errors:** `403` not assigned driver, `409` trip status not in `assigned|en_route|arrived|onboard`, `422` stale/future `captured_at` (`age < -10s` or `age > 120s`), `429` rate limit (< 3s since `received_at`).


8. **`GET /ambulance-tracking/driver/me`** *(NEW)*
* **Roles:** Any authenticated user with a `DriverRegistration`.
* **Response (`200`):** `DriverProfileView`.
* **Errors:** `404` driver registration not found.


9. **`PATCH /ambulance-tracking/driver/availability`** *(NEW)*
* **Roles:** Approved driver (`DriverRegistration.status == "approved"`).
* **Request:** `{"availability": "offline" | "available"}` (setting `"busy"` manually is rejected; backend manages `"busy"`).
* **Response (`200`):** `DriverProfileView`.
* **Errors:** `403` driver not approved, `409` cannot go `offline` while on an active trip (`assigned|en_route|arrived|onboard`).


10. **`POST /ambulance-tracking/driver/location`** *(NEW — idle/available GPS heartbeat)*
* **Roles:** Approved driver.
* **Request:** `{"latitude": 18.52, "longitude": 73.85, "accuracy_m": 10.0, "captured_at": "2026-12-10T16:30:00Z"}`
* **Behavior:** Updates `DriverRegistration` location fields; if driver also has an active trip in `assigned|en_route|arrived|onboard`, mirrors GPS onto `TrackingTrip`.
* **Response (`200`):** `DriverProfileView`.
* **Errors:** `403` driver not approved, `422` `captured_at` older than 120s or >10s in future, `429` < 3s since last update.


11. **`GET /ambulance-tracking/driver/offers`** *(NEW)*
* **Roles:** Approved driver.
* **Behavior:** Runs lazy expiration, returns active `pending` offer (if any) plus recent offers (`limit=20`).
* **Response (`200`):** `list[DispatchOfferView]`.


12. **`POST /ambulance-tracking/offers/{offer_id}/accept`** *(NEW)*
* **Roles:** Approved driver owning the offer.
* **Response (`200`):** `TripView` (`status: "assigned"`).
* **Errors:** `403` not offer owner, `404` offer not found, `409` offer expired/already resolved or driver busy.


13. **`POST /ambulance-tracking/offers/{offer_id}/decline`** *(NEW)*
* **Roles:** Approved driver owning the offer.
* **Behavior:** Marks offer `declined` and immediately dispatches offer to next eligible driver (or sets `no_driver` + `needs_dispatcher = true`).
* **Response (`200`):** `DispatchOfferView` (`status: "declined"`).
* **Errors:** `403` not offer owner, `404` offer not found, `409` offer already expired/resolved.


14. **`GET /ambulance-tracking/driver/active-trip`** *(NEW)*
* **Roles:** Approved driver.
* **Response (`200`):** `TripView | null` (returns current trip in `assigned|en_route|arrived|onboard`, or `null`).



---

### B. Doctor Workspace (`/api/v1/doctor`)

1. **`GET /doctor/workspace`** *(NEW)*
* **Roles:** `doctor` (`403` for other roles).
* **Response (`200`):**
```json
{
  "doctor": {
    "id": "uuid",
    "display_name": "Dr. Ananya Rao",
    "email": "ananya@hospital.org",
    "role": "doctor"
  },
  "hospital": {
    "id": "uuid",
    "name": "City General Hospital",
    "address": "12 MG Road, Pune",
    "city": "Pune"
  },
  "authorized_patients": [
    {
      "grant_id": "uuid",
      "patient_user_id": "uuid",
      "health_id": "uuid",
      "patient_name": "Aarav Kulkarni",
      "blood_group": "O+",
      "granted_at": "2026-12-10T15:00:00Z",
      "expires_at": "2026-12-11T15:00:00Z"
    }
  ],
  "pre_alerts": [
    {
      "id": "uuid",
      "emergency_id": "uuid",
      "hospital_id": "uuid",
      "status": "pending|acknowledged|expired",
      "notice": "Incoming suspected snakebite pre-alert",
      "shared_payload": {},
      "expires_at": "2026-12-10T17:30:00Z",
      "created_at": "2026-12-10T16:15:00Z",
      "responded_at": null,
      "response_note": null
    }
  ],
  "disclaimer": "Patient-reported Medical Passport records only. Verify clinically before treatment."
}

```


* **Notes:** `hospital` is `null` if `user.affiliated_hospital_id` is unset (in which case `pre_alerts` is `[]`). `authorized_patients` includes only non-revoked grants where `expires_at > now()`.


2. **`POST /doctor/pre-alerts/{pre_alert_id}/acknowledge`** *(NEW)*
* **Roles:** `doctor` affiliated with the pre-alert's `hospital_id`.
* **Request:** `{"response_note": "optional string <= 500 chars"}`
* **Response (`200`):** Updated pre-alert object (`status: "acknowledged"`, `responded_by_user_id`, `responded_at`, `response_note`).
* **Errors:** `403` not a doctor or pre-alert belongs to another hospital, `404` pre-alert not found, `409` pre-alert already responded or expired.
