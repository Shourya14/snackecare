class DoctorProfile {
  const DoctorProfile({
    required this.id,
    required this.displayName,
    required this.email,
    required this.role,
  });
  factory DoctorProfile.fromJson(Map<String, dynamic> json) => DoctorProfile(
    id: json['id'] as String,
    displayName: json['display_name'] as String? ?? 'Doctor',
    email: json['email'] as String? ?? '',
    role: json['role'] as String? ?? 'doctor',
  );
  final String id;
  final String displayName;
  final String email;
  final String role;
}

class DoctorHospital {
  const DoctorHospital({required this.id, required this.name, this.address, this.city});
  factory DoctorHospital.fromJson(Map<String, dynamic> json) => DoctorHospital(
    id: json['id'] as String,
    name: json['name'] as String? ?? 'Hospital',
    address: json['address'] as String?,
    city: json['city'] as String?,
  );
  final String id;
  final String name;
  final String? address;
  final String? city;
}

class AuthorizedPatient {
  const AuthorizedPatient({
    required this.grantId,
    required this.patientUserId,
    required this.healthId,
    required this.patientName,
    this.bloodGroup,
    this.grantedAt,
    this.expiresAt,
  });
  factory AuthorizedPatient.fromJson(Map<String, dynamic> json) => AuthorizedPatient(
    grantId: json['grant_id'] as String,
    patientUserId: json['patient_user_id'] as String,
    healthId: json['health_id'] as String,
    patientName: json['patient_name'] as String? ?? 'Name not recorded',
    bloodGroup: json['blood_group'] as String?,
    grantedAt: _date(json['granted_at']),
    expiresAt: _date(json['expires_at']),
  );
  final String grantId;
  final String patientUserId;
  final String healthId;
  final String patientName;
  final String? bloodGroup;
  final DateTime? grantedAt;
  final DateTime? expiresAt;
}

class DoctorPreAlert {
  const DoctorPreAlert({required this.id, required this.emergencyId, required this.hospitalId,
    required this.status, required this.notice, required this.sharedPayload, this.expiresAt,
    this.createdAt, this.respondedAt, this.responseNote});
  factory DoctorPreAlert.fromJson(Map<String, dynamic> json) => DoctorPreAlert(
    id: json['id'] as String,
    emergencyId: json['emergency_id'] as String? ?? '',
    hospitalId: json['hospital_id'] as String? ?? '',
    status: json['status'] as String? ?? 'pending',
    notice: json['notice'] as String? ?? 'Incoming pre-alert',
    sharedPayload: json['shared_payload'] is Map<String, dynamic>
      ? Map<String, dynamic>.unmodifiable(json['shared_payload'] as Map<String, dynamic>)
      : const <String, dynamic>{},
    expiresAt: _date(json['expires_at']),
    createdAt: _date(json['created_at']),
    respondedAt: _date(json['responded_at']),
    responseNote: json['response_note'] as String?,
  );
  final String id;
  final String emergencyId;
  final String hospitalId;
  final String status;
  final String notice;
  final Map<String, dynamic> sharedPayload;
  final DateTime? expiresAt;
  final DateTime? createdAt;
  final DateTime? respondedAt;
  final String? responseNote;
  bool get canAcknowledge => status == 'pending';
}

class DoctorWorkspace {
  const DoctorWorkspace({required this.doctor, required this.authorizedPatients,
    required this.preAlerts, required this.disclaimer, this.hospital});
  factory DoctorWorkspace.fromJson(Map<String, dynamic> json) {
    final hospitalJson = json['hospital'];
    return DoctorWorkspace(
      doctor: DoctorProfile.fromJson(json['doctor'] as Map<String, dynamic>),
      hospital: hospitalJson is Map<String, dynamic>
        ? DoctorHospital.fromJson(hospitalJson) : null,
      authorizedPatients: List<AuthorizedPatient>.unmodifiable(
        (json['authorized_patients'] as List<dynamic>? ?? []).map(
          (e) => AuthorizedPatient.fromJson(e as Map<String, dynamic>),
        ),
      ),
      preAlerts: List<DoctorPreAlert>.unmodifiable(
        (json['pre_alerts'] as List<dynamic>? ?? []).map(
          (e) => DoctorPreAlert.fromJson(e as Map<String, dynamic>),
        ),
      ),
      disclaimer: json['disclaimer'] as String? ??
        'Patient-reported Medical Passport records only. Verify clinically before treatment.',
    );
  }
  final DoctorProfile doctor;
  final DoctorHospital? hospital;
  final List<AuthorizedPatient> authorizedPatients;
  final List<DoctorPreAlert> preAlerts;
  final String disclaimer;
}

DateTime? _date(dynamic value) => value is String ? DateTime.tryParse(value)?.toLocal() : null;
