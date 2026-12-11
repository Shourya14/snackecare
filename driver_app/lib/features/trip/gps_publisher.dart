import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:snakecare_driver/data/driver_repository.dart';

/// Publishes foreground location fixes while the driver is available or on a trip.
/// The caller must obtain explicit consent before calling [start].
class GpsPublisher {
  GpsPublisher(this._repository, this._onState);

  final DriverRepository _repository;
  final void Function(String message, {required bool delivered}) _onState;
  StreamSubscription<Position>? _subscription;
  DateTime? _lastSentAt;
  bool _disposed = false;
  bool _publishing = false;

  bool get isRunning => _subscription != null;

  Future<bool> start() async {
    if (_disposed) return false;
    if (_subscription != null) return true;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _onState('GPS not delivered: location services are turned off.', delivered: false);
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _onState('GPS not delivered: location permission was not granted.', delivered: false);
      return false;
    }

    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 5),
    );

    _subscription = Geolocator.getPositionStream(locationSettings: settings).listen(
      _publish,
      onError: (Object error) {
        _onState('GPS not delivered: location update failed.', delivered: false);
      },
      cancelOnError: false,
    );
    _onState('GPS sharing is active while this app is open.', delivered: true);
    return true;
  }

  Future<void> _publish(Position position) async {
    if (_disposed) return;
    final capturedAt = position.timestamp.toUtc();
    final now = DateTime.now().toUtc();
    final age = now.difference(capturedAt);
    final valid = position.latitude.isFinite &&
        position.longitude.isFinite &&
        position.latitude >= -90 &&
        position.latitude <= 90 &&
        position.longitude >= -180 &&
        position.longitude <= 180 &&
        position.accuracy.isFinite &&
        position.accuracy >= 0 &&
        age >= const Duration(seconds: -10) &&
        age <= const Duration(seconds: 120);

    if (!valid) {
      _onState('GPS not delivered: the location fix is invalid or stale.', delivered: false);
      return;
    }
    if (_lastSentAt != null &&
        now.difference(_lastSentAt!) < const Duration(seconds: 5)) {
      return;
    }

    if (_publishing) return;
    _publishing = true;
    try {
      await _repository.pushLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyM: position.accuracy,
        capturedAt: capturedAt,
      );
      _lastSentAt = now;
      _onState('GPS delivered • accuracy ${position.accuracy.toStringAsFixed(0)} m', delivered: true);
    } catch (_) {
      _onState('GPS not delivered: the server did not accept this update.', delivered: false);
    } finally {
      _publishing = false;
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    _onState('GPS sharing is stopped.', delivered: false);
  }

  Future<void> dispose() async {
    _disposed = true;
    await _subscription?.cancel();
    _subscription = null;
  }
}
