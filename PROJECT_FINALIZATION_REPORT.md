# SnakeCare finalization audit

## Changes made in this source package

- Removed the review/demo data seeder and the local review-database helper scripts.
- Removed the production startup call that seeded twelve fixed Pune hospitals and two hardcoded authority-account references. Production startup now applies Alembic migrations and starts the API only.
- Added a one-time Hive migration that deletes the old bundled hospital snapshot from existing installs.
- Removed the fixed hospital list from offline initialization. Hospital snapshots are now cached only after the authenticated backend hospital-directory endpoint returns records.
- Updated the offline screen to clearly state when no cached directory exists and that cached records do not confirm live hospital availability.
- Added Android Gradle scaffolding for the separate driver app with application ID `com.snakecare.driver`.
- Changed both Android projects to use owner-provided release signing values. Release builds fail rather than silently using a debug key.
- Made the Google Services Gradle plugin conditional on an app-specific `google-services.json`; Firebase is initialized from the app's Dart `FirebaseOptions`.
- Added `ANDROID_RELEASE_SETUP.md` and `scripts/build_android_release.sh` with release prerequisites and build/test commands.

## Source audit result

The review seeder, its fixed Pune directory, hardcoded review-account emails, and production startup invocation are no longer present in the delivered source. Remaining words such as `mock`, `sample`, and `fake` are in test fixtures or comments and are not production app records. The OSM hospital import utility fetches records dynamically from OpenStreetMap and marks imported records as `unverified`; it is not a fixed demo seed and must not be represented as hospital-verified data.

## Not completed / external prerequisites

This environment does not have Flutter, Dart, Gradle, or the Android SDK installed, so Android APKs and Flutter tests could not be run here. Backend tests could not start because the environment lacks the `firebase_admin` Python dependency. Python source compilation completed.

The driver app still requires its own Firebase Android app registration for package `com.snakecare.driver` and newly generated `driver_app/lib/firebase_options.dart`. The checked-in driver options were copied from the patient app and must not be used as the final driver Firebase configuration. The owner must also provide a protected release keystore and its environment variables. These cannot safely be fabricated from the ZIP.

After supplying those external prerequisites, run `scripts/build_android_release.sh`. Install both APKs and verify real sign-in, role permissions, dispatch, driver offer handling, trip updates, GPS, hospital pre-alerts, and production backend connectivity. No claim of successful APK build or end-to-end production validation is made by this audit.
