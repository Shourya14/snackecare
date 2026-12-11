import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/domain/doctor_workspace.dart';

final doctorWorkspaceRepositoryProvider = Provider<DoctorWorkspaceRepository>(
  (ref) => DoctorWorkspaceRepository(ref.watch(dioProvider)),
);

class DoctorWorkspaceRepository {
  DoctorWorkspaceRepository(this._dio);
  final Dio _dio;

  Options _auth(String token) => Options(headers: {'Authorization': 'Bearer $token'});

  Future<DoctorWorkspace> getWorkspace(String token) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/doctor/workspace', options: _auth(token));
    return DoctorWorkspace.fromJson(response.data!);
  }

  Future<DoctorPreAlert> acknowledgePreAlert(String token, String preAlertId,
      {String? responseNote}) async {
    final note = responseNote?.trim();
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/doctor/pre-alerts/$preAlertId/acknowledge',
      data: <String, dynamic>{if (note != null && note.isNotEmpty) 'response_note': note},
      options: _auth(token),
    );
    return DoctorPreAlert.fromJson(response.data!);
  }
}
