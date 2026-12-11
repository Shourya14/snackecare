import 'dart:convert';

/// Represents the location on the patient's body where the snakebite occurred.
enum BiteLocation {
  leg,
  arm,
  hand,
  foot,
  torso,
  head,
  other;

  String get displayLabel => switch (this) {
        BiteLocation.leg => 'Leg',
        BiteLocation.arm => 'Arm',
        BiteLocation.hand => 'Hand',
        BiteLocation.foot => 'Foot',
        BiteLocation.torso => 'Torso',
        BiteLocation.head => 'Head / Neck',
        BiteLocation.other => 'Other',
      };

  static BiteLocation fromString(String s) =>
      BiteLocation.values.firstWhere(
        (e) => e.name == s,
        orElse: () => BiteLocation.leg,
      );
}

/// AVPU scale for responsiveness assessment.
enum AvpuScale {
  alert,
  verbal,
  pain,
  unresponsive;

  String get displayLabel => switch (this) {
        AvpuScale.alert => 'Alert',
        AvpuScale.verbal => 'Verbal',
        AvpuScale.pain => 'Pain',
        AvpuScale.unresponsive => 'Unresponsive',
      };

  static AvpuScale fromString(String s) =>
      AvpuScale.values.firstWhere(
        (e) => e.name == s,
        orElse: () => AvpuScale.alert,
      );
}

/// Vitals measurements recorded at the scene.
class SnakebiteVitals {
  const SnakebiteVitals({
    this.pulsePerMin,
    this.breathsPerMin,
    this.oxygenPercent,
    this.systolicBp,
    this.diastolicBp,
    this.temperatureCelsius,
    this.responsiveness,
  });

  final int? pulsePerMin;
  final int? breathsPerMin;
  final double? oxygenPercent;
  final int? systolicBp;
  final int? diastolicBp;
  final double? temperatureCelsius;
  final AvpuScale? responsiveness;

  bool get isEmpty =>
      pulsePerMin == null &&
      breathsPerMin == null &&
      oxygenPercent == null &&
      systolicBp == null &&
      diastolicBp == null &&
      temperatureCelsius == null &&
      responsiveness == null;

  SnakebiteVitals copyWith({
    int? pulsePerMin,
    int? breathsPerMin,
    double? oxygenPercent,
    int? systolicBp,
    int? diastolicBp,
    double? temperatureCelsius,
    AvpuScale? responsiveness,
    bool clearPulse = false,
    bool clearBreaths = false,
    bool clearOxygen = false,
    bool clearSystolic = false,
    bool clearDiastolic = false,
    bool clearTemp = false,
    bool clearResponsiveness = false,
  }) {
    return SnakebiteVitals(
      pulsePerMin: clearPulse ? null : pulsePerMin ?? this.pulsePerMin,
      breathsPerMin: clearBreaths ? null : breathsPerMin ?? this.breathsPerMin,
      oxygenPercent: clearOxygen ? null : oxygenPercent ?? this.oxygenPercent,
      systolicBp: clearSystolic ? null : systolicBp ?? this.systolicBp,
      diastolicBp: clearDiastolic ? null : diastolicBp ?? this.diastolicBp,
      temperatureCelsius: clearTemp ? null : temperatureCelsius ?? this.temperatureCelsius,
      responsiveness: clearResponsiveness ? null : responsiveness ?? this.responsiveness,
    );
  }

  Map<String, dynamic> toMap() => {
        'pulsePerMin': pulsePerMin,
        'breathsPerMin': breathsPerMin,
        'oxygenPercent': oxygenPercent,
        'systolicBp': systolicBp,
        'diastolicBp': diastolicBp,
        'temperatureCelsius': temperatureCelsius,
        'responsiveness': responsiveness?.name,
      };

  factory SnakebiteVitals.fromMap(Map<String, dynamic> m) => SnakebiteVitals(
        pulsePerMin: m['pulsePerMin'] as int?,
        breathsPerMin: m['breathsPerMin'] as int?,
        oxygenPercent: (m['oxygenPercent'] as num?)?.toDouble(),
        systolicBp: m['systolicBp'] as int?,
        diastolicBp: m['diastolicBp'] as int?,
        temperatureCelsius: (m['temperatureCelsius'] as num?)?.toDouble(),
        responsiveness: m['responsiveness'] != null
            ? AvpuScale.fromString(m['responsiveness'] as String)
            : null,
      );
}

/// A complete Snakebite Emergency Report record.
class SnakebiteReport {
  const SnakebiteReport({
    required this.id,
    required this.createdAt,
    required this.biteLocation,
    this.patientAge,
    this.bitePhotoPath,
    this.latitude,
    this.longitude,
    this.locationAccuracy,
    this.vitals = const SnakebiteVitals(),
    this.notes,
  });

  final String id;
  final DateTime createdAt;
  final BiteLocation biteLocation;
  final int? patientAge;

  /// Absolute local file path to the bite photo (null if none attached).
  final String? bitePhotoPath;

  /// GPS coordinates captured at the scene.
  final double? latitude;
  final double? longitude;
  final double? locationAccuracy;

  final SnakebiteVitals vitals;
  final String? notes;

  String get locationLabel {
    if (latitude == null || longitude == null) return 'Not captured';
    return '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}';
  }

  SnakebiteReport copyWith({
    String? id,
    DateTime? createdAt,
    BiteLocation? biteLocation,
    int? patientAge,
    String? bitePhotoPath,
    double? latitude,
    double? longitude,
    double? locationAccuracy,
    SnakebiteVitals? vitals,
    String? notes,
    bool clearAge = false,
    bool clearPhoto = false,
    bool clearLocation = false,
    bool clearNotes = false,
  }) {
    return SnakebiteReport(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      biteLocation: biteLocation ?? this.biteLocation,
      patientAge: clearAge ? null : patientAge ?? this.patientAge,
      bitePhotoPath: clearPhoto ? null : bitePhotoPath ?? this.bitePhotoPath,
      latitude: clearLocation ? null : latitude ?? this.latitude,
      longitude: clearLocation ? null : longitude ?? this.longitude,
      locationAccuracy: clearLocation ? null : locationAccuracy ?? this.locationAccuracy,
      vitals: vitals ?? this.vitals,
      notes: clearNotes ? null : notes ?? this.notes,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'biteLocation': biteLocation.name,
        'patientAge': patientAge,
        'bitePhotoPath': bitePhotoPath,
        'latitude': latitude,
        'longitude': longitude,
        'locationAccuracy': locationAccuracy,
        'vitals': vitals.toMap(),
        'notes': notes,
      };

  factory SnakebiteReport.fromMap(Map<String, dynamic> m) => SnakebiteReport(
        id: m['id'] as String,
        createdAt: DateTime.parse(m['createdAt'] as String),
        biteLocation: BiteLocation.fromString(m['biteLocation'] as String? ?? 'leg'),
        patientAge: m['patientAge'] as int?,
        bitePhotoPath: m['bitePhotoPath'] as String?,
        latitude: (m['latitude'] as num?)?.toDouble(),
        longitude: (m['longitude'] as num?)?.toDouble(),
        locationAccuracy: (m['locationAccuracy'] as num?)?.toDouble(),
        vitals: m['vitals'] != null
            ? SnakebiteVitals.fromMap(m['vitals'] as Map<String, dynamic>)
            : const SnakebiteVitals(),
        notes: m['notes'] as String?,
      );

  String toJson() => json.encode(toMap());

  factory SnakebiteReport.fromJson(String src) =>
      SnakebiteReport.fromMap(json.decode(src) as Map<String, dynamic>);
}
