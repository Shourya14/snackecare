#!/usr/bin/env bash
set -euo pipefail

: "${API_BASE_URL:?Set API_BASE_URL to the deployed HTTPS SnakeCare API URL}"
: "${SNAKECARE_RELEASE_STORE_FILE:?Set release keystore environment variables; see ANDROID_RELEASE_SETUP.md}"
: "${SNAKECARE_RELEASE_STORE_PASSWORD:?Missing keystore password}"
: "${SNAKECARE_RELEASE_KEY_ALIAS:?Missing key alias}"
: "${SNAKECARE_RELEASE_KEY_PASSWORD:?Missing key password}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PATIENT_FIREBASE_APP_ID="$(grep -E "appId: ['\"]" "${ROOT}/mobile/lib/firebase_options.dart" | sed -n '2p' | sed -E "s/.*appId: ['\"]([^'\"]+).*/\1/")"
DRIVER_FIREBASE_APP_ID="$(grep -E "appId: ['\"]" "${ROOT}/driver_app/lib/firebase_options.dart" | sed -n '2p' | sed -E "s/.*appId: ['\"]([^'\"]+).*/\1/")"
if [[ -z "${DRIVER_FIREBASE_APP_ID}" || "${DRIVER_FIREBASE_APP_ID}" == "${PATIENT_FIREBASE_APP_ID}" ]]; then
  echo "Driver Firebase options are missing or still point to the patient Firebase Android app." >&2
  echo "Register com.snakecare.driver in Firebase and regenerate driver_app/lib/firebase_options.dart." >&2
  exit 2
fi

bootstrap_wrapper() {
  local app_dir="$1"
  local project_name="$2"
  local org="$3"
  if [[ -x "${app_dir}/android/gradlew" && -f "${app_dir}/android/gradle/wrapper/gradle-wrapper.jar" ]]; then
    return
  fi
  echo "Generating missing Gradle wrapper files for ${project_name}"
  local temp_dir
  temp_dir="$(mktemp -d)"
  flutter create --platforms=android --project-name "${project_name}" --org "${org}" "${temp_dir}/bootstrap"
  mkdir -p "${app_dir}/android/gradle/wrapper"
  cp "${temp_dir}/bootstrap/android/gradlew" "${app_dir}/android/gradlew"
  cp "${temp_dir}/bootstrap/android/gradlew.bat" "${app_dir}/android/gradlew.bat"
  cp "${temp_dir}/bootstrap/android/gradle/wrapper/gradle-wrapper.jar" "${app_dir}/android/gradle/wrapper/gradle-wrapper.jar"
  chmod +x "${app_dir}/android/gradlew"
  rm -rf "${temp_dir}"
}

bootstrap_wrapper "${ROOT}/mobile" snakecare_mobile com.example
bootstrap_wrapper "${ROOT}/driver_app" snakecare_driver com.snakecare

for app in mobile driver_app; do
  echo "==> Checking ${app}"
  (
    cd "${ROOT}/${app}"
    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release \
      --dart-define=FIREBASE_ENABLED=true \
      --dart-define="API_BASE_URL=${API_BASE_URL}"
  )
done

echo "Patient APK: ${ROOT}/mobile/build/app/outputs/flutter-apk/app-release.apk"
echo "Driver APK:  ${ROOT}/driver_app/build/app/outputs/flutter-apk/app-release.apk"
