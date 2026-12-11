enum UserRole {
  patient('patient', 'Patient'),
  doctor('doctor', 'Doctor'),
  hospitalAdmin('hospital_admin', 'Hospital Admin'),
  ambulanceDispatcher('ambulance_dispatcher', 'Dispatcher'),
  ambulanceCrew('ambulance_crew', 'Ambulance Crew'),
  governmentAdmin('government_admin', 'Government Admin');

  const UserRole(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static UserRole fromApi(String raw) => UserRole.values.firstWhere(
        (r) => r.apiValue == raw,
        orElse: () => UserRole.patient,
      );
}

UserRole parseRole(String value) => UserRole.fromApi(value);

class AuthUser {
  const AuthUser({
    required this.id,
    required this.role,
    this.name,
    this.email,
    this.hospitalEmployeeId,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
        id: json['id'] as String,
        role: parseRole(json['role'] as String),
        name: json['display_name'] as String?,
        email: json['email'] as String?,
        hospitalEmployeeId: json['hospital_employee_id'] as String?,
      );

  final String id;
  final UserRole role;
  final String? name;
  final String? email;
  final String? hospitalEmployeeId;
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    this.accessExpiresAt,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        accessExpiresAt: json['access_expires_at'] == null
            ? null
            : DateTime.parse(json['access_expires_at'] as String).toLocal(),
        user: AuthUser.fromJson(json['user'] as Map<String, dynamic>),
      );

  final String accessToken;
  final String refreshToken;
  final DateTime? accessExpiresAt;
  final AuthUser user;
}
