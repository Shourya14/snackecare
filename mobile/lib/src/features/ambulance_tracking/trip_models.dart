class EtaEstimate {
  const EtaEstimate({
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.formula,
    required this.disclaimer,
  });

  final double distanceKm;
  final int estimatedMinutes;
  final String formula;
  final String disclaimer;

  factory EtaEstimate.fromJson(Map<String, dynamic> json) => EtaEstimate(
        distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
        estimatedMinutes: (json['estimated_minutes'] as num?)?.toInt() ?? 0,
        formula: json['formula']?.toString() ?? 'straight_line_30kmh',
        disclaimer: json['disclaimer']?.toString() ??
            'rough estimate, not a routing result',
      );
}

class TripView {
  const TripView({
    required this.id,
    required this.hospitalId,
    required this.hospitalName,
    required this.status,
    required this.needsDispatcher,
    this.driverId,
    this.pickupLatitude,
    this.pickupLongitude,
    this.latitude,
    this.longitude,
    this.accuracyM,
    this.capturedAt,
    this.receivedAt,
    this.createdAt,
    this.driverName,
    this.vehicleNumber,
    this.offerDriverName,
    this.offerVehicleNumber,
    this.locationStale = false,
    this.eta,
    this.safetyNotice =
        'SnakeCare registered hospital fleet only — not connected to 108/112 dispatch.',
  });

  final String id;
  final String hospitalId;
  final String hospitalName;
  final String status;
  final bool needsDispatcher;
  final String? driverId;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final double? latitude;
  final double? longitude;
  final double? accuracyM;
  final DateTime? capturedAt;
  final DateTime? receivedAt;
  final DateTime? createdAt;
  final String? driverName;
  final String? vehicleNumber;
  final String? offerDriverName;
  final String? offerVehicleNumber;
  final bool locationStale;
  final EtaEstimate? eta;
  final String safetyNotice;

  bool get isTerminal =>
      const {'completed', 'cancelled', 'no_driver'}.contains(status);

  bool get hasDriverLocation => latitude != null && longitude != null;

  factory TripView.fromJson(Map<String, dynamic> json) {
    final etaJson = json['eta'];
    final offerJson = json['active_offer'];
    final activeOffer = offerJson is Map
        ? Map<String, dynamic>.from(offerJson)
        : <String, dynamic>{};
    return TripView(
      id: json['id']?.toString() ?? '',
      hospitalId: json['hospital_id']?.toString() ?? '',
      hospitalName: json['hospital_name']?.toString() ?? 'Selected hospital',
      status: json['status']?.toString() ?? 'requested',
      needsDispatcher: json['needs_dispatcher'] == true,
      driverId: json['driver_id']?.toString(),
      pickupLatitude: _number(json['pickup_latitude']),
      pickupLongitude: _number(json['pickup_longitude']),
      latitude: _number(json['latitude']),
      longitude: _number(json['longitude']),
      accuracyM: _number(json['accuracy_m']),
      capturedAt: _date(json['captured_at']),
      receivedAt: _date(json['received_at']),
      createdAt: _date(json['created_at']),
      driverName: json['driver_name']?.toString(),
      vehicleNumber: json['vehicle_number']?.toString(),
      offerDriverName: activeOffer['driver_name']?.toString(),
      offerVehicleNumber: activeOffer['vehicle_number']?.toString(),
      locationStale: json['location_stale'] == true,
      eta: etaJson is Map<String, dynamic>
          ? EtaEstimate.fromJson(etaJson)
          : etaJson is Map
              ? EtaEstimate.fromJson(Map<String, dynamic>.from(etaJson))
              : null,
      safetyNotice: json['safety_notice']?.toString() ??
          'SnakeCare registered hospital fleet only — not connected to 108/112 dispatch.',
    );
  }

  static double? _number(dynamic value) =>
      value is num ? value.toDouble() : null;

  static DateTime? _date(dynamic value) => value is String
      ? DateTime.tryParse(value)?.toLocal()
      : null;
}

String tripStatusLabel(String status) => switch (status) {
      'requested' => 'Searching for a driver',
      'offered' => 'Driver offered',
      'assigned' => 'Driver assigned',
      'en_route' => 'On the way',
      'arrived' => 'Driver arrived',
      'onboard' => 'Patient onboard',
      'completed' => 'Trip completed',
      'cancelled' => 'Trip cancelled',
      'no_driver' => 'No driver available — call 112',
      _ => 'Status: ${status.replaceAll('_', ' ')}',
    };
