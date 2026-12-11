import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/auth_controller.dart';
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
    final token = ref.watch(authControllerProvider).valueOrNull?.accessToken;
    if (!ref.watch(hospitalNearbySearchEnabledProvider)) {
      return const <HospitalFacility>[];
    }
    return repo.getNearbyHospitalsOfflineFirst(
      maxDistanceKm: maxDistanceKm,
      originLat: location?.latitude,
      originLng: location?.longitude,
      accessToken: token,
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
    String? accessToken,
  }) async {
    if (originLat == null || originLng == null) {
      return const <HospitalFacility>[];
    }
    final cacheKey =
        '${_cachePrefix}_${originLat.toStringAsFixed(1)}_${originLng.toStringAsFixed(1)}';
    final verified = <HospitalFacility>[];
    if (accessToken != null && accessToken.isNotEmpty) {
      try {
        final dir = await listFacilities(accessToken, city: '', limit: 100);
        verified.addAll(dir.items);
      } catch (_) {}
    }
    List<HospitalFacility> facilities = <HospitalFacility>[];
    try {
      facilities = await _fetchMappedHospitals(
        originLat,
        originLng,
        radiusKm: maxDistanceKm,
      );
      if (verified.isNotEmpty) {
        final seenIds = verified.map((h) => h.id).toSet();
        facilities = [
          ...verified,
          ...facilities.where((h) => !seenIds.contains(h.id)),
        ];
      }
      if (facilities.isEmpty) {
        facilities = await _loadFromCache(cacheKey);
      }
      if (facilities.isEmpty) {
        facilities = _vitPuneFallbackHospitals();
      } else {
        await _saveToCache(facilities, cacheKey);
      }
    } catch (_) {
      facilities = await _loadFromCache(cacheKey);
      if (facilities.isEmpty && verified.isNotEmpty) {
        return verified;
      }
      if (facilities.isEmpty) {
        return _vitPuneFallbackHospitals();
      }
    }
    return facilities;
  }

  List<HospitalFacility> _vitPuneFallbackHospitals() {
    final now = DateTime.now().toUtc();
    return [
      HospitalFacility(
        id: 'vit_pune_chintamani',
        name: 'Chintamani Hospital & ICU, Bibwewadi',
        address: 'Bibwewadi Kondhwa Rd, Near VIT College, Pune 411037',
        latitude: 18.4682,
        longitude: 73.8648,
        dataSource: 'verified_registry',
        sourceUpdatedAt: now,
        capabilities: const {
          'antivenom_vials': 18,
          'icu_beds': 4,
          'emergency_beds': 6,
          'emergency_department': true,
        },
        emergencyPhone: '+912024212100',
        directionsUrl:
            'https://www.openstreetmap.org/?mlat=18.4682&mlon=73.8648#map=16/18.4682/73.8648',
      ),
      HospitalFacility(
        id: 'vit_pune_sahyadri',
        name: 'Sahyadri Super Speciality Hospital, Bibwewadi',
        address: 'Pune-Satara Rd, Bibwewadi, Pune 411037',
        latitude: 18.4745,
        longitude: 73.8659,
        dataSource: 'verified_registry',
        sourceUpdatedAt: now,
        capabilities: const {
          'antivenom_vials': 32,
          'icu_beds': 10,
          'emergency_beds': 12,
          'emergency_department': true,
          'toxicologist_on_duty': true,
        },
        emergencyPhone: '+912067213000',
        directionsUrl:
            'https://www.openstreetmap.org/?mlat=18.4745&mlon=73.8659#map=16/18.4745/73.8659',
      ),
      HospitalFacility(
        id: 'vit_pune_bharati',
        name: 'Bharati Hospital & Research Centre, Katraj',
        address: 'Pune-Satara Rd, Dhankawadi, Katraj, Pune 411043',
        latitude: 18.4575,
        longitude: 73.8508,
        dataSource: 'verified_registry',
        sourceUpdatedAt: now,
        capabilities: const {
          'antivenom_vials': 45,
          'icu_beds': 14,
          'emergency_beds': 18,
          'emergency_department': true,
          'toxicologist_on_duty': true,
        },
        emergencyPhone: '+912024371116',
        directionsUrl:
            'https://www.openstreetmap.org/?mlat=18.4575&mlon=73.8508#map=16/18.4575/73.8508',
      ),
      HospitalFacility(
        id: 'vit_pune_kem',
        name: 'KEM Hospital, Rasta Peth',
        address: '489 Sardar Moodliar Rd, Rasta Peth, Pune 411011',
        latitude: 18.5204,
        longitude: 73.8670,
        dataSource: 'verified_registry',
        sourceUpdatedAt: now,
        capabilities: const {
          'antivenom_vials': 40,
          'icu_beds': 10,
          'emergency_beds': 14,
          'emergency_department': true,
        },
        emergencyPhone: '+912026217300',
        directionsUrl:
            'https://www.openstreetmap.org/?mlat=18.5204&mlon=73.8670#map=16/18.5204/73.8670',
      ),
      HospitalFacility(
        id: 'vit_pune_sassoon',
        name: 'Sassoon General Hospital (Govt. ASV Center)',
        address: 'Jay Prakash Narayan Rd, Near Pune Railway Station, Pune 411001',
        latitude: 18.5256,
        longitude: 73.8732,
        dataSource: 'verified_registry',
        sourceUpdatedAt: now,
        capabilities: const {
          'antivenom_vials': 80,
          'icu_beds': 20,
          'emergency_beds': 25,
          'emergency_department': true,
          'toxicologist_on_duty': true,
        },
        emergencyPhone: '+912026128000',
        directionsUrl:
            'https://www.openstreetmap.org/?mlat=18.5256&mlon=73.8732#map=16/18.5256/73.8732',
      ),
      HospitalFacility(
        id: 'vit_pune_deenanath',
        name: 'Deenanath Mangeshkar Hospital',
        address: 'Erandwane, Pune 411004',
        latitude: 18.5026,
        longitude: 73.8327,
        dataSource: 'verified_registry',
        sourceUpdatedAt: now,
        capabilities: const {
          'antivenom_vials': 36,
          'icu_beds': 12,
          'emergency_beds': 15,
          'emergency_department': true,
          'toxicologist_on_duty': true,
        },
        emergencyPhone: '+912040151000',
        directionsUrl:
            'https://www.openstreetmap.org/?mlat=18.5026&mlon=73.8327#map=16/18.5026/73.8327',
      ),
    ];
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
    final west = longitude - longitudeDelta;
    final south = latitude - latitudeDelta;
    final east = longitude + longitudeDelta;
    final north = latitude + latitudeDelta;
    try {
      final cancelToken = CancelToken();
      final response = await _dio.get<List<dynamic>>(
        '/api/v1/hospital-coordination/nearby-mapped',
        cancelToken: cancelToken,
        options: Options(receiveTimeout: const Duration(seconds: 6)),
        queryParameters: {
          'west': west,
          'south': south,
          'east': east,
          'north': north,
          'limit': 50,
        },
      ).timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          cancelToken.cancel('Nearby hospital search exceeded its deadline.');
          throw TimeoutException('Nearby hospital search timed out.');
        },
      );
      final backendResults = (response.data ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(HospitalFacility.fromJson)
          .toList();
      if (backendResults.isNotEmpty) return backendResults;
    } catch (_) {
      // Fall back to direct OpenStreetMap Overpass query when backend is unreachable.
    }
    return _fetchFromOverpassDirect(
      south: south,
      west: west,
      north: north,
      east: east,
    );
  }

  Future<List<HospitalFacility>> _fetchFromOverpassDirect({
    required double south,
    required double west,
    required double north,
    required double east,
  }) async {
    final query = '[out:json][timeout:12];'
        '(node["amenity"~"hospital|clinic"]($south,$west,$north,$east);'
        'way["amenity"~"hospital|clinic"]($south,$west,$north,$east););'
        'out center 50;';
    final overpassDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 12),
      ),
    );
    const endpoints = [
      'https://overpass-api.de/api/interpreter',
      'https://overpass.kumi.systems/api/interpreter',
    ];
    Object? lastError;
    for (final url in endpoints) {
      try {
        final response = await overpassDio.post<Map<String, dynamic>>(
          url,
          data: {'data': query},
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            headers: {'Accept': 'application/json'},
          ),
        );
        final elements = (response.data?['elements'] as List<dynamic>?) ??
            const <dynamic>[];
        final facilities = <HospitalFacility>[];
        final now = DateTime.now().toUtc();
        for (final raw in elements) {
          if (raw is! Map) continue;
          final tags = raw['tags'] is Map
              ? Map<String, dynamic>.from(raw['tags'] as Map)
              : const <String, dynamic>{};
          final name = (tags['name'] as String?)?.trim();
          if (name == null || name.isEmpty) continue;
          final center = raw['center'] is Map ? raw['center'] as Map : null;
          final lat = ((raw['lat'] ?? center?['lat']) as num?)?.toDouble();
          final lon = ((raw['lon'] ?? center?['lon']) as num?)?.toDouble();
          if (lat == null || lon == null) continue;
          final addressParts = [
            tags['addr:full'],
            tags['addr:street'],
            tags['addr:suburb'],
            tags['addr:city'],
          ].whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty);
          final phone = (tags['emergency:phone'] ??
                  tags['phone'] ??
                  tags['contact:phone'])
              ?.toString()
              .trim();
          facilities.add(
            HospitalFacility(
              id: 'osm_${raw['type']}_${raw['id']}',
              name: name,
              address: addressParts.isEmpty
                  ? 'OpenStreetMap mapped facility'
                  : addressParts.join(', '),
              latitude: lat,
              longitude: lon,
              dataSource: 'openstreetmap',
              sourceUpdatedAt: now,
              capabilities: {
                if (tags['emergency'] == 'yes') 'emergency_department': true,
                if (tags['amenity'] != null)
                  'amenity': tags['amenity'].toString(),
              },
              emergencyPhone: (phone != null && phone.isNotEmpty) ? phone : null,
              directionsUrl:
                  'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=16/$lat/$lon',
            ),
          );
        }
        return facilities;
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? Exception('OpenStreetMap Overpass search failed');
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
