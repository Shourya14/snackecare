enum DriverAvailability { offline, available, busy }

enum DriverRegistrationStatus { pending, approved, rejected, revoked }

enum OfferStatus { pending, accepted, declined, expired, superseded }

enum TripStatus {
  requested,
  offered,
  assigned,
  enRoute,
  arrived,
  onboard,
  completed,
  cancelled,
  noDriver,
}

DriverAvailability _availability(String? value) => switch (value) {
      'available' => DriverAvailability.available,
      'busy' => DriverAvailability.busy,
      _ => DriverAvailability.offline,
    };

DriverRegistrationStatus _registrationStatus(String? value) => switch (value) {
      'approved' => DriverRegistrationStatus.approved,
      'rejected' => DriverRegistrationStatus.rejected,
      'revoked' => DriverRegistrationStatus.revoked,
      _ => DriverRegistrationStatus.pending,
    };

OfferStatus _offerStatus(String? value) => switch (value) {
      'accepted' => OfferStatus.accepted,
      'declined' => OfferStatus.declined,
      'expired' => OfferStatus.expired,
      'superseded' => OfferStatus.superseded,
      _ => OfferStatus.pending,
    };

TripStatus _tripStatus(String? value) => switch (value) {
      'offered' => TripStatus.offered,
      'assigned' => TripStatus.assigned,
      'en_route' => TripStatus.enRoute,
      'arrived' => TripStatus.arrived,
      'onboard' => TripStatus.onboard,
      'completed' => TripStatus.completed,
      'cancelled' => TripStatus.cancelled,
      'no_driver' => TripStatus.noDriver,
      _ => TripStatus.requested,
    };

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

double? _double(Object? value) =>
    value is num ? value.toDouble() : null;


class HospitalOption {
  const HospitalOption({required this.id, required this.name, this.address});

  factory HospitalOption.fromJson(Map<String, dynamic> json) => HospitalOption(
        id: json['id'] as String,
        name: json['name'] as String,
        address: json['address'] as String?,
      );

  final String id;
  final String name;
  final String? address;
}

class DriverProfile {
  const DriverProfile({
    required this.id,
    required this.userId,
    required this.hospitalId,
    required this.status,
    required this.availability,
    this.hospitalName,
    this.driverName,
    this.vehicleNumber,
    this.verificationReference,
    this.latitude,
    this.longitude,
    this.accuracyM,
    this.locationCapturedAt,
    this.locationFresh = false,
  });

  factory DriverProfile.fromJson(Map<String, dynamic> json) => DriverProfile(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        hospitalId: json['hospital_id'] as String,
        hospitalName: json['hospital_name'] as String?,
        driverName: json['driver_name'] as String?,
        vehicleNumber: json['vehicle_number'] as String?,
        status: _registrationStatus(json['status'] as String?),
        verificationReference: json['verification_reference'] as String?,
        availability: _availability(json['availability'] as String?),
        latitude: _double(json['latitude']),
        longitude: _double(json['longitude']),
        accuracyM: _double(json['accuracy_m']),
        locationCapturedAt: _date(json['location_captured_at']),
        locationFresh: json['location_fresh'] as bool? ?? false,
      );

  final String id;
  final String userId;
  final String hospitalId;
  final String? hospitalName;
  final String? driverName;
  final String? vehicleNumber;
  final DriverRegistrationStatus status;
  final String? verificationReference;
  final DriverAvailability availability;
  final double? latitude;
  final double? longitude;
  final double? accuracyM;
  final DateTime? locationCapturedAt;
  final bool locationFresh;
}

class EtaEstimate {
  const EtaEstimate({
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.formula,
    required this.disclaimer,
  });

  factory EtaEstimate.fromJson(Map<String, dynamic> json) => EtaEstimate(
        distanceKm: _double(json['distance_km']) ?? 0,
        estimatedMinutes: json['estimated_minutes'] as int? ?? 0,
        formula: json['formula'] as String? ?? 'straight_line_30kmh',
        disclaimer: json['disclaimer'] as String? ??
            'rough estimate, not a routing result',
      );

  final double distanceKm;
  final int estimatedMinutes;
  final String formula;
  final String disclaimer;
}

class DispatchOffer {
  const DispatchOffer({
    required this.id,
    required this.tripId,
    required this.hospitalId,
    required this.status,
    required this.pickupLatitude,
    required this.pickupLongitude,
    required this.expiresAt,
    required this.createdAt,
    this.hospitalName,
    this.distanceKm,
    this.eta,
    this.secondsRemaining,
  });

  factory DispatchOffer.fromJson(Map<String, dynamic> json) => DispatchOffer(
        id: json['id'] as String,
        tripId: json['trip_id'] as String,
        hospitalId: json['hospital_id'] as String,
        hospitalName: json['hospital_name'] as String?,
        status: _offerStatus(json['status'] as String?),
        pickupLatitude: _double(json['pickup_latitude']) ?? 0,
        pickupLongitude: _double(json['pickup_longitude']) ?? 0,
        distanceKm: _double(json['distance_km']),
        eta: json['eta'] is Map<String, dynamic>
            ? EtaEstimate.fromJson(json['eta'] as Map<String, dynamic>)
            : null,
        expiresAt: _date(json['expires_at']) ?? DateTime.now(),
        secondsRemaining: json['seconds_remaining'] as int?,
        createdAt: _date(json['created_at']) ?? DateTime.now(),
      );

  final String id;
  final String tripId;
  final String hospitalId;
  final String? hospitalName;
  final OfferStatus status;
  final double pickupLatitude;
  final double pickupLongitude;
  final double? distanceKm;
  final EtaEstimate? eta;
  final DateTime expiresAt;
  final int? secondsRemaining;
  final DateTime createdAt;
}

class Trip {
  const Trip({
    required this.id,
    required this.hospitalId,
    required this.status,
    required this.pickupLatitude,
    required this.pickupLongitude,
    this.hospitalName,
    this.driverId,
    this.needsDispatcher = false,
    this.latitude,
    this.longitude,
    this.driverName,
    this.vehicleNumber,
    this.eta,
  });

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
        id: json['id'] as String,
        hospitalId: json['hospital_id'] as String,
        hospitalName: json['hospital_name'] as String?,
        driverId: json['driver_id'] as String?,
        status: _tripStatus(json['status'] as String?),
        needsDispatcher: json['needs_dispatcher'] as bool? ?? false,
        pickupLatitude: _double(json['pickup_latitude']) ?? 0,
        pickupLongitude: _double(json['pickup_longitude']) ?? 0,
        latitude: _double(json['latitude']),
        longitude: _double(json['longitude']),
        driverName: json['driver_name'] as String?,
        vehicleNumber: json['vehicle_number'] as String?,
        eta: json['eta'] is Map<String, dynamic>
            ? EtaEstimate.fromJson(json['eta'] as Map<String, dynamic>)
            : null,
      );

  final String id;
  final String hospitalId;
  final String? hospitalName;
  final String? driverId;
  final TripStatus status;
  final bool needsDispatcher;
  final double pickupLatitude;
  final double pickupLongitude;
  final double? latitude;
  final double? longitude;
  final String? driverName;
  final String? vehicleNumber;
  final EtaEstimate? eta;
}
