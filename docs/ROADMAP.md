# Roadmap

- [x] Module 1 — Project architecture and initialization (approved 2026-08-06)
- [x] Module 2 — Authentication and role-based access (approved 2026-08-06)
- [x] Module 3 — Medical Passport (approved by request to start Module 4 on 2026-08-06)
- [x] Module 4 — Medical reports, OCR, and timeline (approved by request to start Module 5 on 2026-08-06)
- [x] Module 5 — Snakebite emergency decision support (approved by request to start Module 6 on 2026-08-08)
- [x] Module 6 — Hospital recommendation and coordination (approved by request to start Module 7 on 2026-08-08)
- [x] Module 7 — Hospital dashboard and approved antivenom inventory (approved by request to start Module 8 on 2026-08-10)
- [ ] Module 8 — Safety-gated 112 emergency handoff simulation (implemented; awaiting approval)
- [x] Module 9 — Ambulance dispatch, doctor workspace, and separate driver app (documentation and operational validation remain in progress)
- [ ] Module 10 — Dynamic AI Medical Passport
- [ ] Module 11 — Emergency QR and live timeline
- [ ] Module 12 — Production deployment

Module 8 provides a consented local simulation, a server-side Gemini intent classifier with deterministic source-bound answers, and a manual 112 dialler action; it cannot contact ERSS. The hospital-fleet dispatch workflow described in Module 9 is separate from that simulation and is not connected to ERSS or 108/112 dispatch.


## Module 9 — Ambulance dispatch, doctor workspace, and driver app

**Implemented in the project workflow:**
- Backend hospital-fleet trip booking, nearest-driver offer dispatch, 45-second offer expiry and cascade, manual dispatcher assignment, trip status transitions, and driver location/availability.
- Doctor workspace for active Medical Passport grant metadata and hospital pre-alert acknowledgement.
- Patient booking experience and a separate Flutter driver app with availability, offer, active-trip, and foreground GPS workflows.
- Driver-app tests, setup documentation, and a dedicated CI job.

**Next:**
- Run the full backend and Flutter test suites in CI, including PostgreSQL-backed dispatch tests.
- Exercise concurrent offer acceptance and manual assignment against PostgreSQL under load.
- Verify Firebase client configuration and Android foreground-location behavior on physical devices.
- Validate operational procedures with participating hospitals; do not treat software status as proof of a real emergency-service dispatch.

See [Module 9 documentation](module-09/README.md) and the [dispatch API contract](ai_plan/API_CONTRACT.md).
