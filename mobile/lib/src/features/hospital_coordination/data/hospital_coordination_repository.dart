import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/domain/hospital_recommendation.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/data/offline_resilience_store.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';

final hospitalSecureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

final hospitalNearbySearchEnabledProvider = StateProvider<bool>((ref) => false);

final hospitalCoordinationRepositoryProvider =
    Provider<HospitalCoordinationRepository>(
  (ref) => HospitalCoordinationRepository(
    ref.watch(dioProvider),
    storage: ref.watch(hospitalSecureStorageProvider),
  ),
);

final nearbyHospitalsProvider =
    FutureProvider.family<List<HospitalFacility>, double>(
  (ref, maxDistanceKm) async {
    final repo = ref.watch(hospitalCoordinationRepositoryProvider);
    final location = ref.watch(emergencyLocationProvider);
    if (!ref.watch(hospitalNearbySearchEnabledProvider)) {
      return const <HospitalFacility>[];
    }
    return repo.getNearbyHospitalsOfflineFirst(
      maxDistanceKm: maxDistanceKm,
      originLat: location?.latitude,
      originLng: location?.longitude,
    );
  },
);

class HospitalCoordinationRepository {
  HospitalCoordinationRepository(this._dio, {FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();
  final Dio _dio;
  final FlutterSecureStorage _storage;

  static const String _cachePrefix = 'snakecare_cached_hospitals';

  Options _auth(String token) =>
      Options(headers: {'Authorization': 'Bearer $token'});

  Future<List<HospitalFacility>> getNearbyHospitalsOfflineFirst({
    double? originLat,
    double? originLng,
    double maxDistanceKm = 25.0,
  }) async {
    if (originLat == null || originLng == null) {
      return const <HospitalFacility>[];
    }
    final cacheKey =
        '${_cachePrefix}_${originLat.toStringAsFixed(1)}_${originLng.toStringAsFixed(1)}';
    List<HospitalFacility> facilities = <HospitalFacility>[];
    try {
      facilities = await _fetchMappedHospitals(
        originLat,
        originLng,
        radiusKm: maxDistanceKm,
      );
      if (facilities.isEmpty) {
        facilities = await _loadFromCache(cacheKey);
      } else {
        await _saveToCache(facilities, cacheKey);
      }
    } catch (_) {
      facilities = await _loadFromCache(cacheKey);
      if (facilities.isEmpty) rethrow;
    }
    return facilities;
  }

  Future<void> _saveToCache(
    List<HospitalFacility> hospitals,
    String key,
  ) async {
    try {
      final jsonList = hospitals
          .map(
            (h) => {
              'id': h.id,
              'name': h.name,
              'address': h.address,
              'latitude': h.latitude,
              'longitude': h.longitude,
              'data_source': h.dataSource,
              'source_updated_at': h.sourceUpdatedAt.toIso8601String(),
              'capabilities': h.capabilities,
              'emergency_phone': h.emergencyPhone,
              'directions_url': h.directionsUrl,
            },
          )
          .toList();
      await _storage.write(key: key, value: json.encode(jsonList));
    } catch (_) {}
  }

  Future<List<HospitalFacility>> _loadFromCache(String key) async {
    try {
      final raw = await _storage.read(key: key);
      if (raw != null && raw.isNotEmpty) {
        final parsed = json.decode(raw) as List<dynamic>;
        return parsed
            .map(
              (item) => HospitalFacility.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<List<HospitalFacility>> _fetchMappedHospitals(
    double latitude,
    double longitude, {
    required double radiusKm,
  }) async {
    final latitudeDelta = radiusKm / 111.0;
    final longitudeDelta = radiusKm /
        (111.0 * math.cos(latitude * math.pi / 180).abs().clamp(0.2, 1.0));
    final cancelToken = CancelToken();
    final response = await _dio.get<List<dynamic>>(
      '/api/v1/hospital-coordination/nearby-mapped',
      cancelToken: cancelToken,
      options: Options(receiveTimeout: const Duration(seconds: 15)),
      queryParameters: {
        'west': longitude - longitudeDelta,
        'south': latitude - latitudeDelta,
        'east': longitude + longitudeDelta,
        'north': latitude + latitudeDelta,
        'limit': 50,
      },
    ).timeout(
      const Duration(seconds: 14),
      onTimeout: () {
        cancelToken.cancel('Nearby hospital search exceeded its deadline.');
        throw TimeoutException('Nearby hospital search timed out.');
      },
    );
    return (response.data ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(HospitalFacility.fromJson)
        .toList();
  }

  Future<HospitalDirectoryResult> listFacilities(
    String token, {
    String city = 'Pune',
    int limit = 50,
    String? search,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/hospital-coordination/facilities',
      queryParameters: {
        'city': city,
        'limit': limit,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
      options: _auth(token),
    );
    final result = HospitalDirectoryResult.fromJson(response.data!);
    await OfflineResilienceStore.cacheHospitals(
      result.items
          .map(
            (facility) => <String, dynamic>{
              'id': facility.id,
              'name': facility.name,
              'address': facility.address,
              'latitude': facility.latitude,
              'longitude': facility.longitude,
              'data_source': facility.dataSource,
              'status': facility.sourceLabel,
              'source_updated_at': facility.sourceUpdatedAt.toUtc().toIso8601String(),
            },
          )
          .toList(growable: false),
    );
    return result;
  }

  Future<HospitalRecommendationResult> recommend(
    String token, {
    required String emergencyId,
    double? latitude,
    double? longitude,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/hospital-coordination/recommendations',
      data: {
        'emergency_id': emergencyId,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      },
      options: _auth(token),
    );
    return HospitalRecommendationResult.fromJson(response.data!);
  }

  Future<Map<String, dynamic>> createPreAlert(
    String token, {
    required String emergencyId,
    required String hospitalId,
    required bool shareSymptoms,
    required bool shareVitals,
    required bool shareLocation,
    required bool shareNotes,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/hospital-coordination/pre-alerts',
      data: {
        'emergency_id': emergencyId,
        'hospital_id': hospitalId,
        'share_symptoms': shareSymptoms,
        'share_vitals': shareVitals,
        'share_location': shareLocation,
        'share_notes': shareNotes,
      },
      options: _auth(token),
    );
    return response.data!;
  }

  Future<Map<String, dynamic>> createResourceRequest(
    String token, {
    required String preAlertId,
    required bool antivenom,
    required bool emergencyBed,
    required bool icu,
    required bool ventilator,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/hospital-coordination/resource-requests',
      data: {
        'pre_alert_id': preAlertId,
        'antivenom_readiness': antivenom,
        'emergency_bed': emergencyBed,
        'icu_readiness': icu,
        'ventilator_readiness': ventilator,
      },
      options: _auth(token),
    );
    return response.data!;
  }
}
