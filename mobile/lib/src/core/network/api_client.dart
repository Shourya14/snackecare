import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/core/config/app_config.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/data/offline_resilience_store.dart';

String normalizeApiBaseUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return AppConfig.apiBaseUrl;
  return trimmed.endsWith('/')
      ? trimmed.substring(0, trimmed.length - 1)
      : trimmed;
}

final apiBaseUrlProvider = StateProvider<String>((Ref ref) {
  return normalizeApiBaseUrl(
    OfflineResilienceStore.apiBaseUrlOverride ?? AppConfig.apiBaseUrl,
  );
});

final dioProvider = Provider<Dio>((Ref ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 15),
      headers: <String, String>{'Accept': 'application/json'},
    ),
  );
});
