import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/data/hospital_coordination_repository.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/domain/hospital_recommendation.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';

/// Haversine distance calculator between two GPS coordinates in kilometers.
double calculateDistanceKm(double lat1, double lon1, double lat2, double lon2) {
  const double p = 0.017453292519943295; // Math.PI / 180
  final double a = 0.5 -
      math.cos((lat2 - lat1) * p) / 2 +
      math.cos(lat1 * p) *
          math.cos(lat2 * p) *
          (1 - math.cos((lon2 - lon1) * p)) /
          2;
  return 12742 * math.asin(math.sqrt(a)); // 2 * R; R = 6371 km
}

/// A hospital facility dynamically ranked and scored for current triage urgency and distance.
class RankedHospitalFacility {
  const RankedHospitalFacility({
    required this.facility,
    required this.distanceKm,
    required this.estimatedEtaMinutes,
    required this.matchScore,
    required this.hasAntivenom,
    required this.antivenomVials,
    required this.isIcuAvailable,
    required this.isVentilatorAvailable,
    required this.isToxicologistOnDuty,
    required this.recommendationReason,
    required this.urgencyMatchLabel,
    required this.badgeColor,
    required this.isTopRecommendation,
    required this.rank,
  });

  final HospitalFacility facility;
  final double distanceKm;
  final int estimatedEtaMinutes;
  final double matchScore;
  final bool hasAntivenom;
  final int antivenomVials;
  final bool isIcuAvailable;
  final bool isVentilatorAvailable;
  final bool isToxicologistOnDuty;
  final String recommendationReason;
  final String urgencyMatchLabel;
  final Color badgeColor;
  final bool isTopRecommendation;
  final int rank;

  String get name => facility.name;
  String get address => facility.address;
  String? get emergencyPhone => facility.emergencyPhone;
  String get id => facility.id;
  double get latitude => facility.latitude;
  double get longitude => facility.longitude;
  bool get availabilityKnown =>
      facility.availability != null || facility.capabilities['verified_at'] != null;
}

/// Pure ranking function that evaluates and sorts hospitals based on live triage urgency and GPS position.
List<RankedHospitalFacility> rankHospitalsForEmergency({
  required List<HospitalFacility> facilities,
  TriageResult? triageResult,
  EmergencyGpsLocation? userLocation,
  double maxDistanceKm = 50.0,
}) {
  final risk = triageResult?.risk;
  final score = triageResult?.score ?? 0;

  if (userLocation == null || facilities.isEmpty) {
    return const <RankedHospitalFacility>[];
  }
  final userLat = userLocation.latitude;
  final userLng = userLocation.longitude;

  List<RankedHospitalFacility> _scoreAndFilter(List<HospitalFacility> targetList, double maxDist) {
    final scored = <RankedHospitalFacility>[];
    for (final f in targetList) {
      // 1. Calculate actual live distance
      final calculatedDist = calculateDistanceKm(userLat, userLng, f.latitude, f.longitude);
      final distanceKm = double.parse(calculatedDist.toStringAsFixed(1));

      // Filter out hospitals exceeding distance slider
      if (distanceKm > maxDist) continue;

      // 2. Extract capabilities
      final caps = f.capabilities;
      final bool hasAsv = (caps['antivenom'] as bool?) ?? false;
      final int asvVials = (caps['antivenom_vials'] as num?)?.toInt() ?? 0;
      final bool hasIcu = (caps['icu'] as bool?) ?? false;
      final int ventilators = (caps['ventilators'] as num?)?.toInt() ?? 0;
      final bool hasToxicologist = (caps['toxicologist_on_duty'] as bool?) ?? false;
      final availabilityKnown = f.availability != null || caps['verified_at'] != null;

      // 3. Dynamic Scoring Formula
      double matchScore = 50.0;
      String reason = '';
      String urgencyLabel = '';
      Color badgeColor = AppTheme.primaryContainer;

      if (!availabilityKnown) {
        matchScore -= distanceKm * 2.0;
        reason = 'Map listing only. Call to confirm emergency services and antivenom availability.';
        urgencyLabel = 'Availability unverified';
        badgeColor = AppTheme.outline;
      } else if (risk == TriageRisk.critical) {
        // CRITICAL URGENCY: Antivenom & Resuscitation equipment dominate
        if (hasAsv && asvVials >= 10) {
          matchScore += 40;
        } else if (hasAsv && asvVials > 0) {
          matchScore += 20;
        } else {
          matchScore -= 80; // Heavy penalty: Cannot manage critical envenomation
        }

        if (hasIcu) matchScore += 15;
        if (ventilators > 0) matchScore += 15;
        if (hasToxicologist) matchScore += 10;

        // Minor distance penalty among equipped hospitals
        matchScore -= (distanceKm * 0.8);

        if (hasAsv && asvVials >= 10 && hasIcu) {
          reason = 'Optimal for CRITICAL Risk: High ASV stock ($asvVials vials) + 24/7 ICU & Ventilators.';
          urgencyLabel = 'Best for Critical Triage';
          badgeColor = AppTheme.error;
        } else if (hasAsv && asvVials > 0) {
          reason = 'Antivenom available ($asvVials vials). ICU support available.';
          urgencyLabel = 'Antivenom Equipped';
          badgeColor = const Color(0xFFD97706);
        } else {
          reason = '⚠️ No confirmed antivenom stock. Not recommended for critical neurotoxic bite.';
          urgencyLabel = 'No ASV Stock';
          badgeColor = AppTheme.outline;
        }
      } else if (risk == TriageRisk.high) {
        // HIGH URGENCY: Antivenom priority + moderate distance penalty
        if (hasAsv && asvVials >= 10) {
          matchScore += 35;
        } else if (hasAsv && asvVials > 0) {
          matchScore += 22;
        } else {
          matchScore -= 50;
        }

        if (hasIcu) matchScore += 12;
        if (ventilators > 0) matchScore += 10;
        matchScore -= (distanceKm * 1.2);

        if (hasAsv && asvVials >= 8) {
          reason = 'High ASV inventory ($asvVials vials) & active emergency team ($distanceKm km).';
          urgencyLabel = 'Top High-Risk Match';
          badgeColor = const Color(0xFFD97706);
        } else if (hasAsv) {
          reason = 'Antivenom in stock ($asvVials vials). Close proximity ($distanceKm km).';
          urgencyLabel = 'Equipped Facility';
          badgeColor = const Color(0xFF0284C7);
        } else {
          reason = 'Stabilization only. Transfer required for antivenom administration.';
          urgencyLabel = 'Stabilization Only';
          badgeColor = AppTheme.outline;
        }
      } else if (risk == TriageRisk.moderate) {
        // MODERATE URGENCY: Balanced distance & ASV
        if (hasAsv) matchScore += 25;
        if (hasIcu) matchScore += 8;
        matchScore -= (distanceKm * 1.5);

        if (hasAsv) {
          reason = 'Nearest antivenom-equipped facility ($asvVials vials) for definitive observation.';
          urgencyLabel = 'Recommended Facility';
          badgeColor = const Color(0xFF0284C7);
        } else {
          reason = 'Closest clinic ($distanceKm km) for primary wound care and transfer.';
          urgencyLabel = 'Primary Care';
          badgeColor = AppTheme.outline;
        }
      } else {
        // LOW RISK OR UNASSESSED: Proximity is primary factor
        matchScore -= (distanceKm * 2.0);
        if (hasAsv) matchScore += 15;

        reason = 'Closest medical facility ($distanceKm km) for bite evaluation and observation.';
        urgencyLabel = 'Nearest Medical Center';
        badgeColor = AppTheme.primaryContainer;
      }

      // Estimate realistic road ETA (approx 40 km/h in district roads + 3 min response)
      final etaMinutes = math.max(4, (distanceKm * 1.5).round() + 3);

      scored.add(
        RankedHospitalFacility(
          facility: f,
          distanceKm: distanceKm,
          estimatedEtaMinutes: etaMinutes,
          matchScore: matchScore,
          hasAntivenom: hasAsv,
          antivenomVials: asvVials,
          isIcuAvailable: hasIcu,
          isVentilatorAvailable: ventilators > 0,
          isToxicologistOnDuty: hasToxicologist,
          recommendationReason: reason,
          urgencyMatchLabel: urgencyLabel,
          badgeColor: badgeColor,
          isTopRecommendation: false,
          rank: 0,
        ),
      );
    }
    return scored;
  }

  final scoredList = _scoreAndFilter(facilities, maxDistanceKm);

  // Sort descending by score
  scoredList.sort((a, b) => b.matchScore.compareTo(a.matchScore));

  // Assign ranks and top recommendation flag
  return [
    for (int i = 0; i < scoredList.length; i++)
      RankedHospitalFacility(
        facility: scoredList[i].facility,
        distanceKm: scoredList[i].distanceKm,
        estimatedEtaMinutes: scoredList[i].estimatedEtaMinutes,
        matchScore: scoredList[i].matchScore,
        hasAntivenom: scoredList[i].hasAntivenom,
        antivenomVials: scoredList[i].antivenomVials,
        isIcuAvailable: scoredList[i].isIcuAvailable,
        isVentilatorAvailable: scoredList[i].isVentilatorAvailable,
        isToxicologistOnDuty: scoredList[i].isToxicologistOnDuty,
        recommendationReason: scoredList[i].recommendationReason,
        urgencyMatchLabel: scoredList[i].urgencyMatchLabel,
        badgeColor: scoredList[i].badgeColor,
        isTopRecommendation: i == 0,
        rank: i + 1,
      ),
  ];
}

/// Global provider for dynamically ranked hospitals based on current triage risk and GPS position.
final dynamicallyRankedHospitalsProvider =
    Provider.family<List<RankedHospitalFacility>, double>((ref, maxDistanceKm) {
  final triage = ref.watch(triageResultProvider);
  final userLocation = ref.watch(emergencyLocationProvider);
  final repoHospitals = ref.watch(nearbyHospitalsProvider(maxDistanceKm)).valueOrNull ?? const <HospitalFacility>[];

  return rankHospitalsForEmergency(
    facilities: repoHospitals,
    triageResult: triage,
    userLocation: userLocation,
    maxDistanceKm: maxDistanceKm,
  );
});

/// Convenience provider for the single #1 Top Recommended Hospital.
final topRecommendedHospitalProvider = Provider<RankedHospitalFacility?>((ref) {
  final ranked = ref.watch(dynamicallyRankedHospitalsProvider(50.0));
  return ranked.isNotEmpty ? ranked.first : null;
});
