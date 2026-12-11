# SnakeCare Android release build

This repository is prepared for release builds, but release APKs must be signed with a keystore controlled by the project owner. Never commit the keystore or its passwords.

## 1. Required tools

- Flutter SDK compatible with Dart `>=3.5.0 <4.0.0` in both app `pubspec.yaml` files.
- Android SDK / Android Studio command-line tools and JDK 17.
- A reachable HTTPS SnakeCare API URL.

## 2. Firebase configuration

### Patient app

`mobile/lib/firebase_options.dart` contains the Firebase options already present in the supplied project. Confirm that the Android Firebase app registered in Firebase Console corresponds to the Android application ID in `mobile/android/app/build.gradle.kts` (`com.example.snakecare_mobile`). If it does not, regenerate the options with FlutterFire CLI.

### Driver app

The driver app has its own Android application ID: `com.snakecare.driver`. Register this exact package as a separate Android app in the same Firebase project, enable the required Firebase Authentication providers, and run FlutterFire configuration for `driver_app/`. Replace `driver_app/lib/firebase_options.dart` with the generated options for that driver Android app. The copied patient options are not proof of a valid driver registration.

If using Firebase Messaging or the Google Services Gradle plugin, place the app-specific `google-services.json` at the relevant app's `android/app/google-services.json`. It is intentionally not included in this source archive.

## 3. Create and protect a release keystore

Create a long-lived upload/release key using Android Studio or `keytool`. Back it up securely. Use the same key for future updates to each app where possible. Do not share the private key or passwords in source control.

Set these environment variables in the shell running Gradle (use an absolute keystore path):

- `SNAKECARE_RELEASE_STORE_FILE`
- `SNAKECARE_RELEASE_STORE_PASSWORD`
- `SNAKECARE_RELEASE_KEY_ALIAS`
- `SNAKECARE_RELEASE_KEY_PASSWORD`

Release builds intentionally fail if these are missing; they never fall back to debug signing.

## 4. Build and test

Patient app:

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --release \
  --dart-define=FIREBASE_ENABLED=true \
  --dart-define=API_BASE_URL=https://YOUR-API-HOST
```

Driver app (after generating its own Firebase options):

```bash
cd driver_app
flutter pub get
flutter analyze
flutter test
flutter build apk --release \
  --dart-define=FIREBASE_ENABLED=true \
  --dart-define=API_BASE_URL=https://YOUR-API-HOST
```

Expected outputs:

- `mobile/build/app/outputs/flutter-apk/app-release.apk`
- `driver_app/build/app/outputs/flutter-apk/app-release.apk`

## 5. Verification still required

Install both APKs on supported Android devices. Test Firebase sign-in, role authorization, patient booking, driver approval, offer acceptance/decline, trip state transitions, foreground GPS permission and publishing, hospital pre-alerts, and backend error/offline handling. A successful build alone does not prove these live workflows work.

The driver Firebase app registration/options and owner-controlled release keystore are external credentials and cannot be generated from the source ZIP.
