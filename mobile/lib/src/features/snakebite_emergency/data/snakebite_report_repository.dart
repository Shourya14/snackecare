import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/snakebite_report.dart';

// ---------------------------------------------------------------------------
// SnakebiteReportRepository — persistent offline storage using FlutterSecureStorage
// Follows the same pattern as QuickSosRepository in this feature.
// ---------------------------------------------------------------------------
class SnakebiteReportRepository {
  SnakebiteReportRepository({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _reportsKey = 'snakecare_snakebite_reports_v1';

  List<SnakebiteReport> _cache = [];

  Future<void> init() async {
    try {
      final json = await _storage.read(key: _reportsKey);
      if (json != null && json.isNotEmpty) {
        final list = jsonDecode(json) as List<dynamic>;
        _cache = list
            .map((e) => SnakebiteReport.fromMap(e as Map<String, dynamic>))
            .toList();
        // Sort newest-first
        _cache.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }
    } catch (_) {
      // Fall back to empty list on storage error
    }
  }

  List<SnakebiteReport> getReports() => List.unmodifiable(_cache);

  SnakebiteReport? getById(String id) {
    try {
      return _cache.firstWhere((r) => r.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveReport(SnakebiteReport report) async {
    final idx = _cache.indexWhere((r) => r.id == report.id);
    if (idx >= 0) {
      _cache[idx] = report;
    } else {
      _cache.insert(0, report);
    }
    await _persist();
  }

  Future<void> deleteReport(String id) async {
    _cache.removeWhere((r) => r.id == id);
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final encoded = jsonEncode(_cache.map((r) => r.toMap()).toList());
      await _storage.write(key: _reportsKey, value: encoded);
    } catch (_) {}
  }
}

// ---------------------------------------------------------------------------
// Riverpod Providers
// ---------------------------------------------------------------------------
final snakebiteReportRepositoryProvider =
    Provider<SnakebiteReportRepository>((ref) {
  final repo = SnakebiteReportRepository();
  repo.init();
  return repo;
});

/// Async provider that loads all saved snakebite reports.
final snakebiteReportsProvider =
    FutureProvider<List<SnakebiteReport>>((ref) async {
  final repo = ref.watch(snakebiteReportRepositoryProvider);
  await repo.init();
  return repo.getReports();
});
