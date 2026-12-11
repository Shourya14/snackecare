import 'package:dio/dio.dart';

/// API adapter for the patient-facing ambulance booking workflow.
/// Keeps HTTP paths and authentication headers out of the presentation layer.
class TrackingRepository {
  TrackingRepository({required Dio dio, required String accessToken})
      : _dio = dio,
        _options = Options(
          headers: <String, String>{'Authorization': 'Bearer $accessToken'},
        );

  static const String _base = '/api/v1/ambulance-tracking';
  final Dio _dio;
  final Options _options;

  Future<List<Map<String, dynamic>>> getHospitals({String search = ''}) async {
    final response = await _dio.get<List<dynamic>>(
      '$_base/hospitals',
      queryParameters: <String, dynamic>{'search': search},
      options: _options,
    );
    return (response.data ?? <dynamic>[])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getPatientTrips() async {
    final response = await _dio.get<List<dynamic>>(
      '$_base/trips',
      queryParameters: <String, dynamic>{'scope': 'all', 'limit': 50},
      options: _options,
    );
    return (response.data ?? <dynamic>[])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> requestAmbulance({
    required String hospitalId,
    required double latitude,
    required double longitude,
  }) async {
    await _dio.post<dynamic>(
      '$_base/trips',
      data: <String, dynamic>{
        'hospital_id': hospitalId,
        'latitude': latitude,
        'longitude': longitude,
        'share_pickup_consent': true,
      },
      options: _options,
    );
  }

  Future<void> cancelTrip(String tripId) async {
    await _dio.post<dynamic>(
      '$_base/trips/$tripId/status',
      data: <String, dynamic>{'status': 'cancelled'},
      options: _options,
    );
  }
}
