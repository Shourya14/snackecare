/// Runtime configuration shared by the standalone driver application.
class AppConfig {
  AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://snakecare-api-0yhu.onrender.com',
  );

  static const firebaseEnabled = bool.fromEnvironment(
    'FIREBASE_ENABLED',
    defaultValue: false,
  );

  static const apiPrefix = '/api/v1';
  static const sessionPath = '$apiPrefix/auth/session';
}
