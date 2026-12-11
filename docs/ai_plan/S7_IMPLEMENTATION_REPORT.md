# S7 — Flutter Patient Booking UI

## Implemented

- Added `mobile/lib/src/features/ambulance_tracking/data/tracking_repository.dart` as the patient booking API adapter for hospital search, patient trip history, trip creation and cancellation.
- Updated `patient_booking_screen.dart` to use the repository rather than issuing HTTP requests directly from the presentation layer.
- Preserved explicit consent before collecting/sharing pickup GPS; pickup coordinates are submitted only after the patient accepts the consent dialog.
- Preserved the 5-second foreground polling cycle and pause/resume behaviour when the app backgrounds or resumes.
- Added separate **Active request** and **History** tabs. The active tab shows the current request (including `no_driver` escalation); the history tab shows previous requests and an honest empty state.
- Preserved offered-versus-assigned wording, cancellation confirmation, direct Call 112 action, OSM attribution, stale-location messaging and the straight-line ETA disclaimer.
- Added a **Request hospital ambulance** entry to `PatientEmergencyCenter`, exposing booking/tracking through the patient emergency flow without redesigning the existing home screen.
- Added widget coverage for active/history tab separation and the empty history state.

## Tests and verification

- Source-level structural checks: balanced Dart delimiters in the modified patient screen and test file.
- ZIP integrity: verified after packaging.
- `flutter analyze` and `flutter test`: **not run**. Flutter and Dart SDK executables are not installed in this environment. No Flutter test pass is claimed.

## Files changed

- `mobile/lib/src/features/ambulance_tracking/data/tracking_repository.dart` (new)
- `mobile/lib/src/features/ambulance_tracking/patient_booking_screen.dart`
- `mobile/lib/src/features/auth/presentation/auth_gate.dart`
- `mobile/test/patient_booking_test.dart`
- `docs/ai_plan/S7_IMPLEMENTATION_REPORT.md` (new)

## Notes

The booking workflow coordinates requests only with registered hospital fleets. It is not connected to 108/112 dispatch. The UI retains direct 112 calling and does not describe an offered request as a confirmed ambulance.
