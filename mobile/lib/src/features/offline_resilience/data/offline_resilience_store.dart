import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

class OfflineResilienceStore {
  const OfflineResilienceStore._();

  static const boxName = 'snakecare_offline_resilience';
  static const _keyName = 'snakecare_offline_hive_key_v1';

  static Future<void> initialize() async {
    await Hive.initFlutter();
    if (Hive.isBoxOpen(boxName)) return;
    if (kIsWeb) {
      await Hive.openBox<dynamic>(boxName);
    } else {
      const storage = FlutterSecureStorage();
      var encoded = await storage.read(key: _keyName);
      if (encoded == null) {
        encoded = base64UrlEncode(Hive.generateSecureKey());
        await storage.write(key: _keyName, value: encoded);
      }
      await Hive.openBox<dynamic>(
        boxName,
        encryptionCipher: HiveAesCipher(base64Url.decode(encoded)),
      );
    }
    final box = Hive.box<dynamic>(boxName);

    // Migration: older builds populated this key with a fixed review-only list.
    // Remove that legacy data once. Newer builds may populate the same cache only
    // from an authenticated/backend-sourced hospital response.
    const legacyHospitalSnapshotCleanupKey =
        'legacy_hospital_snapshot_cleanup_v2';
    if (box.get(legacyHospitalSnapshotCleanupKey) != true) {
      await box.delete('hospital_snapshot');
      await box.delete('hospital_snapshot_at');
      await box.put(legacyHospitalSnapshotCleanupKey, true);
    }
  }

  static Box<dynamic> get box => Hive.box<dynamic>(boxName);
  static bool get isReady => Hive.isBoxOpen(boxName);

  static String? get apiBaseUrlOverride {
    if (!isReady) return null;
    final value = box.get('api_base_url_override');
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  static Future<void> setApiBaseUrlOverride(String? url) async {
    if (!isReady) return;
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) {
      await box.delete('api_base_url_override');
    } else {
      await box.put('api_base_url_override', trimmed);
    }
  }

  static List<Map<String, dynamic>> get hospitals {
    if (!isReady) return const <Map<String, dynamic>>[];
    return (box.get('hospital_snapshot', defaultValue: const <dynamic>[])
            as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: false);
  }

  /// Cache only hospital directory records returned by the backend. No bundled
  /// or synthetic hospital records are created by the app.
  static Future<void> cacheHospitals(
    List<Map<String, dynamic>> hospitals,
  ) async {
    if (!isReady) return;
    await box.put('hospital_snapshot', hospitals);
    await box.put(
      'hospital_snapshot_at',
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  static DateTime? get hospitalSnapshotAt {
    if (!isReady) return null;
    final value = box.get('hospital_snapshot_at');
    if (value is! String) return null;
    return DateTime.tryParse(value);
  }

  static int get pendingCount {
    if (!isReady) return 0;
    return (box.get('sos_outbox', defaultValue: const <dynamic>[]) as List)
        .length;
  }

  static Future<void> queueSos(Map<String, dynamic> payload) async {
    if (!isReady) return;
    final current = List<dynamic>.from(
      box.get('sos_outbox', defaultValue: const <dynamic>[]) as List,
    );
    current.add({
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'attempts': 0,
      'status': 'pending',
      'next_attempt_at': DateTime.now().toUtc().toIso8601String(),
      'payload': payload,
    });
    await box.put('sos_outbox', current);
  }

  static Map<dynamic, dynamic>? get activeTrip {
    if (!isReady) return null;
    final raw = box.get('active_trip');
    return raw is Map<dynamic, dynamic> ? raw : null;
  }

  static Future<void> clearTrip() async {
    if (!isReady) return;
    await box.delete('active_trip');
  }

  static Future<void> saveTrip({
    required String contact,
    required DateTime expectedReturn,
  }) async {
    if (!isReady) return;
    await box.put('active_trip', {
      'contact': contact,
      'expected_return': expectedReturn.toIso8601String(),
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}
