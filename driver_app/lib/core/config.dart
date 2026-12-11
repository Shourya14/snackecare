import '../src/core/config/app_config.dart';

/// Backwards-compatible alias for the original S8/S9 feature code.
class DriverAppConfig {
  DriverAppConfig._();
  static const String apiBaseUrl = AppConfig.apiBaseUrl;
  static const bool firebaseEnabled = AppConfig.firebaseEnabled;
}
