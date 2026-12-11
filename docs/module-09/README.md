# Module 9 — Ambulance Dispatch, Doctor Workspace & Driver App

## Scope and architecture

Module 9 adds four connected parts:

- **Patient booking:** the patient Flutter app creates and monitors a trip for a selected hospital fleet.
- **Backend dispatch:** FastAPI ambulance-tracking routes delegate eligibility, ranking, offer expiry/cascade, assignment, status transitions, location updates, and ETA calculation to the dispatch service.
- **Doctor workspace:** a doctor-only backend module returns hospital context, active Medical Passport grant metadata, and incoming hospital pre-alerts. Detailed clinical history remains on the existing Medical Passport endpoints and their per-request access checks.
- **Driver application:** `driver_app/` is a separate Flutter app using the same backend and Firebase project. Approved drivers manage availability, respond to offers, update trip status, and publish foreground location.

The backend is authoritative for trip and offer state. Clients poll rather than relying on push delivery. A SnakeCare hospital-fleet request is not an emergency-service dispatch.

## Dispatch workflow

1. A patient selects a hospital, consents to pickup-location sharing, and submits a trip request.
2. The backend filters for drivers registered to that hospital, approved, available, not already occupied by an active trip or pending offer, not the patient, and with a location captured less than 120 seconds ago.
3. Eligible drivers are ranked by straight-line haversine distance. Ties are broken by driver registration ID.
4. The nearest eligible driver receives a pending offer with a 45-second expiry.
5. A driver may accept or decline. Expiry is processed lazily on reads and mutations; decline immediately starts the next-offer cascade.
6. If no eligible driver remains, the trip becomes `no_driver` and `needs_dispatcher` is true. An authorized hospital dispatcher or administrator may manually assign an eligible driver.
7. Patient and driver clients poll for updates and display only the state returned by the backend.

## Trip state machine

| From | To | Actor | Rule / side effect |
| --- | --- | --- | --- |
| New | `offered` | System | Eligible driver found; create pending 45-second offer. |
| New | `no_driver` | System | No eligible driver; set `needs_dispatcher=true`. |
| `offered` | `offered` | System | Offer declined/expired; cascade to next eligible driver. |
| `offered` | `assigned` | Offered driver | Accept own pending offer; driver becomes `busy`. |
| `offered` | `no_driver` | System | Candidate list exhausted; dispatcher action needed. |
| `requested`, `offered`, `no_driver` | `assigned` | Hospital admin, affiliated dispatcher, government admin | Manual assignment supersedes pending offers; driver becomes `busy`. |
| `assigned` | `en_route` | Assigned driver | Driver begins travel to pickup. |
| `en_route` | `arrived` | Assigned driver | Driver reaches pickup. |
| `arrived` | `onboard` | Assigned driver | Patient is onboard. |
| `assigned`, `en_route`, `arrived` | `onboard` | Assigned driver | Backward-compatible direct transition. |
| `onboard` | `completed` | Assigned driver | Trip GPS is scrubbed; driver becomes available. |
| Active states and `no_driver` | `cancelled` | Patient owner or authorized hospital authority | Pending offers are superseded; GPS is scrubbed; assigned driver becomes available. |

Terminal states are `completed`, `cancelled`, and `no_driver`. Active states are `requested`, `offered`, `assigned`, `en_route`, `arrived`, and `onboard`.

## Endpoint summary

Base prefix: `/api/v1`. Endpoints require a backend bearer token. Timestamps are ISO-8601 UTC strings.

### Ambulance tracking and dispatch

Base path: `/ambulance-tracking`.

| Method and path | Authorized actor | Purpose |
| --- | --- | --- |
| `GET /workspace` | Authenticated user | Existing tracking workspace plus current driver's offers; processes expired offers. |
| `POST /trips` | Authenticated patient | Create trip with `hospital_id`, `latitude`, `longitude`, `share_pickup_consent`. |
| `GET /trips` | Authenticated user | List scoped trips; `scope=active\|history\|all`, `limit` 1–100. |
| `GET /trips/{trip_id}` | Patient owner, assigned driver, authorized hospital authority | Read one authorized trip. |
| `POST /trips/{trip_id}/assign` | Hospital manager, affiliated dispatcher, government admin | Manually assign using `driver_id`. |
| `POST /trips/{trip_id}/status` | Assigned driver; patient or authorized hospital authority for cancellation | Transition status; optional cancellation reason up to 250 characters. |
| `POST /trips/{trip_id}/location` | Assigned approved driver | Publish trip location and capture timestamp. |
| `GET /driver/me` | Authenticated user with driver registration | Read driver profile. |
| `PATCH /driver/availability` | Approved driver | Set `offline` or `available`; backend controls `busy`. |
| `POST /driver/location` | Approved driver | Publish driver GPS heartbeat. |
| `GET /driver/offers` | Approved driver | Read own recent and pending offers. |
| `POST /offers/{offer_id}/accept` | Approved driver who owns the offer | Accept own pending offer. |
| `POST /offers/{offer_id}/decline` | Approved driver who owns the offer | Decline and cascade to the next driver. |
| `GET /driver/active-trip` | Approved driver | Read active trip or `null`. |

Trip and offer responses use `TripView`, `DriverProfileView`, and `DispatchOfferView` from `docs/ai_plan/API_CONTRACT.md`. ETA fields are `distance_km`, `estimated_minutes`, `formula`, and `disclaimer`.

### Doctor workspace

Base path: `/doctor`.

| Method and path | Authorized actor | Purpose |
| --- | --- | --- |
| `GET /workspace` | Doctor only | Read doctor and hospital metadata, authorized patient grant metadata, incoming pre-alerts, and clinical-verification disclaimer. |
| `POST /pre-alerts/{pre_alert_id}/acknowledge` | Doctor affiliated with the alert's hospital | Acknowledge an unexpired, unanswered pre-alert; optional `response_note` up to 500 characters. |

The workspace includes only non-revoked grants whose expiry is later than the current time. It exposes list metadata, not detailed passport clinical history. Pre-alert access is limited to the doctor's affiliated hospital.

## ETA and safety wording

ETA is a straight-line estimate using a nominal 30 km/h calculation:

`estimated_minutes = max(1, round((distance_km / 30.0) * 60))`

Every ETA must be labelled **"rough estimate, not a routing result"**. It is not a road route, traffic estimate, or guaranteed arrival time.

The trip response safety notice is: **"SnakeCare registered hospital fleet only — not connected to 108/112 dispatch."**

Do not label a request booked, confirmed, or assigned until the backend reports `assigned` or a later state. `offered` means a driver has received an offer; it does not mean that the driver has accepted. `no_driver` means no eligible driver was found and dispatcher action is needed. Keep the existing medical-device disclaimer and patient-reported-data warnings.

## Known operational limits

- **Polling, not push:** clients poll approximately every five seconds; there are no WebSockets, push notifications, or background dispatch worker in this workflow.
- **Lazy offer expiry:** expiry/cascade is processed when an ambulance-tracking endpoint is read or mutated.
- **Straight-line ETA:** the estimate does not use road networks, traffic, or a routing API.
- **No payments:** the workflow does not collect fares or process payments.
- **No 112 integration:** this hospital-fleet workflow does not contact or dispatch India's emergency service. Users must retain the option to call 112 directly when needed.
- **Foreground GPS:** driver location is consented and foreground-only; location freshness and delivery state must be visible. Clients must not imply an undelivered fix reached the backend.
- **Hospital approval:** drivers must be approved by their hospital before becoming eligible for dispatch.
