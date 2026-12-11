import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// Global Emergency & Triage State — accessible across all features.
/// ─────────────────────────────────────────────────────────────────────────────

/// GPS Coordinates and address snapshot for emergency 112 reporting.
class EmergencyGpsLocation {
  const EmergencyGpsLocation({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.address,
  });

  final double latitude;
  final double longitude;
  final double? accuracy;
  final String? address;

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(4)}° N, ${longitude.toStringAsFixed(4)}° E';

  String get spokenCoordinates =>
      'Latitude ${latitude.toStringAsFixed(4)}, Longitude ${longitude.toStringAsFixed(4)}';
}

/// Structured summary built for 112 emergency calls and TTS reading.
class Emergency112Summary {
  const Emergency112Summary({
    required this.spokenScript,
    required this.urgencyText,
    required this.locationText,
    required this.symptomsText,
    required this.callerNotes,
    required this.actionNeeded,
  });

  /// Natural spoken script designed for flutter_tts reading aloud.
  final String spokenScript;

  /// High-contrast summary blocks for caller to read on screen.
  final String urgencyText;
  final String locationText;
  final String symptomsText;
  final String callerNotes;
  final String actionNeeded;
}

/// Notifier for current speech transcript.
class EmergencyTranscriptNotifier extends StateNotifier<String> {
  EmergencyTranscriptNotifier() : super('');
  void update(String transcript) => state = transcript.trim();
  void clear() => state = '';
}

/// Notifier for current emergency GPS location.
class EmergencyLocationNotifier extends StateNotifier<EmergencyGpsLocation?> {
  EmergencyLocationNotifier() : super(null);
  void update(EmergencyGpsLocation location) => state = location;
  void clear() => state = null;
}

/// Notifier that owns and mutates the triage assessment for the current session.
class TriageNotifier extends StateNotifier<TriageResult?> {
  TriageNotifier() : super(null);

  /// Runs the on-device engine and saves the result globally.
  void calculate(Set<TriageSymptom> symptoms) {
    state = calculateTriageRisk(symptoms);
  }

  /// Clears the assessment (e.g. when starting a new incident).
  void reset() => state = null;
}

/// Global provider for triage assessment.
final triageResultProvider =
    StateNotifierProvider<TriageNotifier, TriageResult?>(
  (ref) => TriageNotifier(),
);

/// Global provider for current transcript from voice input.
final emergencyTranscriptProvider =
    StateNotifierProvider<EmergencyTranscriptNotifier, String>(
  (ref) => EmergencyTranscriptNotifier(),
);

/// Global provider for current emergency location.
final emergencyLocationProvider =
    StateNotifierProvider<EmergencyLocationNotifier, EmergencyGpsLocation?>(
  (ref) => EmergencyLocationNotifier(),
);

/// Convenience read-only provider for current [TriageRisk].
final currentTriageRiskProvider = Provider<TriageRisk?>((ref) {
  return ref.watch(triageResultProvider)?.risk;
});

/// Pure function to build the 112 read-aloud script and visual display data.
Emergency112Summary buildEmergency112Summary({
  TriageResult? triageResult,
  EmergencyGpsLocation? location,
  String? transcript,
}) {
  // 1. Urgency description
  final risk = triageResult?.risk;
  final score = triageResult?.score ?? 0;
  final String urgencyText;
  final String spokenUrgency;

  if (risk != null) {
    urgencyText = '${risk.label} ($score/100 points) — ${risk.description}';
    spokenUrgency = 'The calculated triage risk is ${risk.label} with a severity score of $score out of 100.';
  } else {
    urgencyText = 'POTENTIAL SNAKEBITE EMERGENCY (Awaiting full assessment)';
    spokenUrgency = 'This is a potential snakebite emergency requiring urgent medical response.';
  }

  // 2. Location
  final String locationText;
  final String spokenLocation;
  if (location != null) {
    final addr = location.address != null && location.address!.isNotEmpty
        ? ' (${location.address})'
        : '';
    locationText = '${location.formattedCoordinates}$addr';
    spokenLocation = 'The victim is at ${location.spokenCoordinates}${location.address != null && location.address!.isNotEmpty ? ", near ${location.address}" : ""}.';
  } else {
    locationText = 'GPS Location: Solapur District, Maharashtra (GPS Pending)';
    spokenLocation = 'Location is Solapur District, Maharashtra. Precise GPS coordinates are being updated.';
  }

  // 3. Symptoms
  final symptoms = triageResult?.symptoms ?? {};
  final String symptomsText;
  final String spokenSymptoms;
  if (symptoms.isNotEmpty) {
    final list = symptoms.map((s) => s.label).join(', ');
    symptomsText = list;
    spokenSymptoms = 'Observed symptoms include: $list.';
  } else {
    symptomsText = 'Acute snakebite suspected. Local swelling / pain.';
    spokenSymptoms = 'Acute snakebite envenomation is suspected with local pain and swelling.';
  }

  // 4. Caller Transcript / Notes
  final String callerNotes;
  final String spokenNotes;
  final cleanTranscript = (transcript ?? '').trim();
  if (cleanTranscript.isNotEmpty) {
    callerNotes = '"$cleanTranscript"';
    spokenNotes = 'Caller reported: $cleanTranscript.';
  } else {
    callerNotes = 'No additional voice transcript recorded.';
    spokenNotes = '';
  }

  // 5. Action Needed
  final String actionNeeded = (risk == TriageRisk.critical || risk == TriageRisk.high)
      ? 'IMMEDIATE Advanced Life Support (ALS) Ambulance with Polyvalent Snake Antivenom (ASV) & Oxygen/Ventilator support.'
      : 'Immediate EMS transport to the nearest Anti-Snake Venom equipped hospital.';

  final String spokenAction = (risk == TriageRisk.critical || risk == TriageRisk.high)
      ? 'Please dispatch an emergency ambulance with antivenom and respiratory support immediately.'
      : 'Please dispatch an ambulance with antivenom capability immediately.';

  // 6. Complete Spoken Script for TTS
  final StringBuffer sb = StringBuffer();
  sb.write('Emergency snakebite report. ');
  sb.write('$spokenUrgency ');
  sb.write('$spokenLocation ');
  sb.write('$spokenSymptoms ');
  if (spokenNotes.isNotEmpty) {
    sb.write('$spokenNotes ');
  }
  sb.write(spokenAction);

  return Emergency112Summary(
    spokenScript: sb.toString(),
    urgencyText: urgencyText,
    locationText: locationText,
    symptomsText: symptomsText,
    callerNotes: callerNotes,
    actionNeeded: actionNeeded,
  );
}

/// Global provider for the active 112 emergency summary.
final emergency112SummaryProvider = Provider<Emergency112Summary>((ref) {
  final triage = ref.watch(triageResultProvider);
  final location = ref.watch(emergencyLocationProvider);
  final transcript = ref.watch(emergencyTranscriptProvider);

  return buildEmergency112Summary(
    triageResult: triage,
    location: location,
    transcript: transcript,
  );
});
