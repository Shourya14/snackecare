import 'package:dio/dio.dart';
import 'package:snakecare_driver/domain/models.dart';

class DriverRepository {
  DriverRepository(this._dio, this._accessToken);

  final Dio _dio;
  final String _accessToken;

  Options get _auth => Options(
        headers: <String, String>{
          'Authorization': 'Bearer $_accessToken',
        },
      );

  Future<List<HospitalOption>> getHospitals({String search = ''}) async {
    final response = await _dio.get<List<dynamic>>(
      '/api/v1/ambulance-tracking/hospitals',
      queryParameters: <String, dynamic>{if (search.trim().isNotEmpty) 'search': search.trim()},
      options: _auth,
    );
    return (response.data ?? <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(HospitalOption.fromJson)
        .toList(growable: false);
  }

  Future<void> register({
    required String hospitalId,
    required String driverName,
    required String vehicleNumber,
    required String verificationReference,
  }) async {
    await _dio.post<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/drivers',
      data: <String, dynamic>{
        'hospital_id': hospitalId,
        'driver_name': driverName.trim(),
        'vehicle_number': vehicleNumber.trim(),
        'verification_reference': verificationReference.trim(),
      },
      options: _auth,
    );
  }

  Future<DriverProfile> getProfile() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/driver/me',
      options: _auth,
    );
    return DriverProfile.fromJson(response.data!);
  }

  Future<DriverProfile> setAvailability(DriverAvailability availability) async {
    if (availability == DriverAvailability.busy) {
      throw ArgumentError('The backend controls the busy state.');
    }
    final response = await _dio.patch<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/driver/availability',
      data: <String, dynamic>{
        'availability': availability.name,
      },
      options: _auth,
    );
    return DriverProfile.fromJson(response.data!);
  }

  Future<DriverProfile> pushLocation({
    required double latitude,
    required double longitude,
    required double accuracyM,
    required DateTime capturedAt,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/driver/location',
      data: <String, dynamic>{
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_m': accuracyM,
        'captured_at': capturedAt.toUtc().toIso8601String(),
      },
      options: _auth,
    );
    return DriverProfile.fromJson(response.data!);
  }

  Future<List<DispatchOffer>> getOffers() async {
    final response = await _dio.get<List<dynamic>>(
      '/api/v1/ambulance-tracking/driver/offers',
      options: _auth,
    );
    return (response.data ?? <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(DispatchOffer.fromJson)
        .toList(growable: false);
  }

  Future<Trip> acceptOffer(String offerId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/offers/$offerId/accept',
      options: _auth,
    );
    return Trip.fromJson(response.data!);
  }

  Future<DispatchOffer> declineOffer(String offerId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/offers/$offerId/decline',
      options: _auth,
    );
    return DispatchOffer.fromJson(response.data!);
  }

  Future<Trip?> getActiveTrip() async {
    final response = await _dio.get<dynamic>(
      '/api/v1/ambulance-tracking/driver/active-trip',
      options: _auth,
    );
    if (response.data == null) return null;
    return Trip.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Trip> updateTripStatus(String tripId, TripStatus status) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/ambulance-tracking/trips/$tripId/status',
      data: <String, dynamic>{'status': _statusValue(status)},
      options: _auth,
    );
    return Trip.fromJson(response.data!);
  }

  String _statusValue(TripStatus status) => switch (status) {
        TripStatus.enRoute => 'en_route',
        TripStatus.noDriver => 'no_driver',
        _ => status.name,
      };
}
