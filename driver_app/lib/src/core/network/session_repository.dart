import 'package:dio/dio.dart';
import '../config/app_config.dart';
import '../security/token_store.dart';

class BackendSession {
  const BackendSession({required this.accessToken, required this.refreshToken, required this.userRole});
  final String accessToken;
  final String refreshToken;
  final String userRole;

  bool get canUseDriverApp => userRole == 'ambulance_crew' || userRole == 'patient';
  bool get isRegistrationFallback => userRole == 'patient';

  factory BackendSession.fromJson(Map<String, dynamic> json) {
    final access = json['access_token'];
    final refresh = json['refresh_token'];
    if (access is! String || access.isEmpty || refresh is! String || refresh.isEmpty) {
      throw const FormatException('Backend returned an invalid session response.');
    }
    final user = json['user'];
    final role = user is Map<String, dynamic> ? user['role'] : null;
    if (role is! String || role.isEmpty) {
      throw const FormatException('Backend session did not include the user role.');
    }
    return BackendSession(accessToken: access, refreshToken: refresh, userRole: role);
  }
}

/// Exchanges a Firebase ID token for the API's short-lived backend JWT session.
class SessionRepository {
  SessionRepository(this._dio, this._tokens);
  final Dio _dio;
  final TokenStore _tokens;

  Future<BackendSession> createSession(String firebaseIdToken) async {
    final response = await _dio.post<Map<String, dynamic>>(
      AppConfig.sessionPath,
      data: {'firebase_id_token': firebaseIdToken},
    );
    final session = BackendSession.fromJson(response.data ?? const {});
    await _tokens.save(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    return session;
  }

  Future<void> signOut() => _tokens.clear();
}
