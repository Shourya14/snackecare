import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_driver/domain/models.dart';

void main() {
  group('DriverProfile', () {
    test('parses approved driver and location fields', () {
      final profile = DriverProfile.fromJson({
        'id': 'driver-1',
        'user_id': 'user-1',
        'hospital_id': 'hospital-1',
        'hospital_name': 'City Hospital',
        'driver_name': 'Asha',
        'vehicle_number': 'MH12AB1234',
        'status': 'approved',
        'availability': 'available',
        'latitude': 18.52,
        'longitude': 73.85,
        'accuracy_m': 8,
        'location_captured_at': '2026-12-10T10:00:00Z',
        'location_fresh': true,
      });

      expect(profile.status, DriverRegistrationStatus.approved);
      expect(profile.availability, DriverAvailability.available);
      expect(profile.driverName, 'Asha');
      expect(profile.latitude, 18.52);
      expect(profile.locationFresh, isTrue);
    });

    test('uses safe defaults for unknown enum values', () {
      final profile = DriverProfile.fromJson({
        'id': 'd',
        'user_id': 'u',
        'hospital_id': 'h',
        'status': 'unexpected',
        'availability': 'unexpected',
      });
      expect(profile.status, DriverRegistrationStatus.pending);
      expect(profile.availability, DriverAvailability.offline);
    });
  });

  test('parses offer, ETA disclaimer and expiry', () {
    final offer = DispatchOffer.fromJson({
      'id': 'offer-1',
      'trip_id': 'trip-1',
      'hospital_id': 'hospital-1',
      'status': 'pending',
      'pickup_latitude': 18.5,
      'pickup_longitude': 73.8,
      'distance_km': 4.2,
      'eta': {
        'distance_km': 4.2,
        'estimated_minutes': 9,
        'formula': 'straight_line_30kmh',
        'disclaimer': 'rough estimate, not a routing result',
      },
      'expires_at': '2026-12-10T10:00:45Z',
      'created_at': '2026-12-10T10:00:00Z',
      'seconds_remaining': 32,
    });

    expect(offer.status, OfferStatus.pending);
    expect(offer.eta!.estimatedMinutes, 9);
    expect(offer.eta!.disclaimer, 'rough estimate, not a routing result');
    expect(offer.secondsRemaining, 32);
    expect(offer.expiresAt.isUtc, isFalse);
  });

  test('maps API status strings to Dart trip statuses', () {
    final trip = Trip.fromJson({
      'id': 'trip-1',
      'hospital_id': 'hospital-1',
      'status': 'en_route',
      'pickup_latitude': 18.5,
      'pickup_longitude': 73.8,
      'needs_dispatcher': true,
    });
    expect(trip.status, TripStatus.enRoute);
    expect(trip.needsDispatcher, isTrue);
  });
}
