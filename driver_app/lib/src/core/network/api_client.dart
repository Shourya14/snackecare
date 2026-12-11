import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../security/token_store.dart';

class BackendAuthInterceptor extends Interceptor {
  BackendAuthInterceptor(this._tokens);
  final TokenStore _tokens;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // The Firebase-to-backend exchange is the only unauthenticated API call.
    if (options.path != AppConfig.sessionPath &&
        options.headers['Authorization'] == null) {
      final token = await _tokens.readAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }
}

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 40),
    sendTimeout: const Duration(seconds: 20),
    headers: const {'Accept': 'application/json'},
  ));
  dio.interceptors.add(BackendAuthInterceptor(ref.watch(tokenStoreProvider)));
  return dio;
});
