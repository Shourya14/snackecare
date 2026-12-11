/// On-device snakebite triage engine.
///
/// All computation is pure Dart with no network dependency.
///
/// ──────────────────────────────────────────────────────────────
/// SCORING WEIGHTS (tune here as needed)
/// ──────────────────────────────────────────────────────────────
///
/// Symptom                | Points | Rationale
/// -----------------------|--------|-------------------------------
/// Unconsciousness        |   40   | Immediate life-threat (CNS collapse)
/// Difficulty breathing   |   35   | Respiratory failure (neurotoxic / systemic)
/// Drooping eyelids       |   30   | Early ptosis = neurotoxin confirmed
/// Severe bleeding        |   25   | Haemotoxic envenomation with coagulopathy
/// Spreading swelling     |   15   | Cytotoxic tissue destruction spreading
/// Vomiting               |   10   | Systemic absorption, early toxidrome
/// Pain at bite           |    5   | Universal but non-specific
/// Unknown snake          |    8   | Uncertainty penalty — treat conservatively
///
/// Risk Bands:
///   0–9    → LOW       (possible dry bite or minimal envenomation)
///  10–29   → MODERATE  (definite envenomation, watch closely)
///  30–64   → HIGH      (significant envenomation, urgent antivenom)
///   65+    → CRITICAL  (life-threatening, resuscitation priority)
///
/// A CRITICAL override is triggered when ≥2 of the top-3 neural
/// symptoms (unconsciousness, difficulty breathing, drooping eyelids)
/// are present simultaneously, regardless of total score.
/// ──────────────────────────────────────────────────────────────
library triage_engine;

/// An individual assessable symptom.
enum TriageSymptom {
  difficultyBreathing,
  droopingEyelids,
  unconsciousness,
  severeBleedingOrBruising,
  vomiting,
  spreadingSwelling,
  painAtBiteSite,
  unknownSnake;

  /// Human-readable display label.
  String get label => switch (this) {
        TriageSymptom.difficultyBreathing => 'Difficulty Breathing',
        TriageSymptom.droopingEyelids => 'Drooping Eyelids',
        TriageSymptom.unconsciousness => 'Unconsciousness',
        TriageSymptom.severeBleedingOrBruising => 'Severe Bleeding / Bruising',
        TriageSymptom.vomiting => 'Vomiting',
        TriageSymptom.spreadingSwelling => 'Spreading Swelling',
        TriageSymptom.painAtBiteSite => 'Pain at Bite Site',
        TriageSymptom.unknownSnake => 'Unknown Snake Species',
      };

  /// Warning icon to accompany the chip.
  String get emoji => switch (this) {
        TriageSymptom.difficultyBreathing => '🫁',
        TriageSymptom.droopingEyelids => '👁️',
        TriageSymptom.unconsciousness => '🧠',
        TriageSymptom.severeBleedingOrBruising => '🩸',
        TriageSymptom.vomiting => '🤢',
        TriageSymptom.spreadingSwelling => '🔴',
        TriageSymptom.painAtBiteSite => '⚡',
        TriageSymptom.unknownSnake => '🐍',
      };

  /// Points assigned when this symptom is present.
  int get weight => switch (this) {
        TriageSymptom.unconsciousness => 40,
        TriageSymptom.difficultyBreathing => 35,
        TriageSymptom.droopingEyelids => 30,
        TriageSymptom.severeBleedingOrBruising => 25,
        TriageSymptom.spreadingSwelling => 15,
        TriageSymptom.unknownSnake => 8,
        TriageSymptom.vomiting => 10,
        TriageSymptom.painAtBiteSite => 5,
      };
}

/// Computed risk level from the triage engine.
enum TriageRisk {
  low,
  moderate,
  high,
  critical;

  String get label => switch (this) {
        TriageRisk.low => 'LOW',
        TriageRisk.moderate => 'MODERATE',
        TriageRisk.high => 'HIGH',
        TriageRisk.critical => 'CRITICAL',
      };

  String get description => switch (this) {
        TriageRisk.low =>
          'Possible dry bite or minimal envenomation. Monitor closely.',
        TriageRisk.moderate =>
          'Definite envenomation detected. Transport to hospital urgently.',
        TriageRisk.high =>
          'Significant envenomation. Antivenom required — activate emergency services now.',
        TriageRisk.critical =>
          'Life-threatening. Begin resuscitation protocol immediately.',
      };
}

/// The complete result of one triage calculation.
class TriageResult {
  const TriageResult({
    required this.symptoms,
    required this.score,
    required this.risk,
    required this.calculatedAt,
  });

  final Set<TriageSymptom> symptoms;
  final int score;
  final TriageRisk risk;
  final DateTime calculatedAt;

  /// First-aid guidance paired to this risk level.
  List<String> get dos => switch (risk) {
        TriageRisk.low => [
            '✅ Keep patient calm and completely still.',
            '✅ Immobilise the bitten limb at heart level.',
            '✅ Remove jewellery near bite site.',
            '✅ Mark swelling boundary with pen every 15 min.',
            '✅ Go to nearest hospital even if symptoms seem mild.',
          ],
        TriageRisk.moderate => [
            '✅ Call 112 immediately — state snakebite emergency.',
            '✅ Lay patient flat; immobilise bitten limb.',
            '✅ Loosen tight clothing around bite area.',
            '✅ Record time of bite and symptom onset.',
            '✅ Keep airway clear; be ready to turn to recovery position.',
          ],
        TriageRisk.high => [
            '✅ Call 112 NOW — demand antivenom-ready hospital.',
            '✅ Place in recovery position if breathing is noisy.',
            '✅ Maintain airway; prepare to give rescue breaths.',
            '✅ Note all symptoms for medical handover.',
            '✅ Do not give anything by mouth.',
          ],
        TriageRisk.critical => [
            '🚨 Begin CPR if patient is unresponsive and not breathing.',
            '🚨 Call 112 and keep line open — request advanced life support.',
            '🚨 Maintain airway; turn to recovery position if breathing.',
            '🚨 Record time of all interventions for medics.',
            '🚨 Prepare medical passport / ID for handover to EMS.',
          ],
      };

  List<String> get donts => switch (risk) {
        TriageRisk.low => [
            '❌ Do NOT cut or suck the wound.',
            '❌ Do NOT apply tourniquet or pressure bandage.',
            '❌ Do NOT give alcohol or painkillers.',
            '❌ Do NOT let patient walk.',
          ],
        TriageRisk.moderate => [
            '❌ Do NOT leave patient alone.',
            '❌ Do NOT cut, suck or wash the wound forcefully.',
            '❌ Do NOT apply ice or tourniquet.',
            '❌ Do NOT give food, water, or medication.',
          ],
        TriageRisk.high => [
            '❌ Do NOT allow any movement or exertion.',
            '❌ Do NOT apply tourniquet — worsens tissue damage.',
            '❌ Do NOT use traditional remedies.',
            '❌ Do NOT delay transport for any reason.',
          ],
        TriageRisk.critical => [
            '❌ Do NOT stop CPR until EMS arrives.',
            '❌ Do NOT remove from sight even for a moment.',
            '❌ Do NOT apply compression to bitten limb.',
            '❌ Do NOT wait — every minute increases fatality risk.',
          ],
      };
}

/// ─────────────────────────────────────────────────────────────────────────────
/// Pure scoring function — stateless, testable, no Flutter dependency.
/// ─────────────────────────────────────────────────────────────────────────────
TriageResult calculateTriageRisk(Set<TriageSymptom> symptoms) {
  final int rawScore =
      symptoms.fold(0, (sum, s) => sum + s.weight);

  // Neural override: if ≥2 of the 3 top neurotoxic symptoms are present,
  // always classify as CRITICAL regardless of total score.
  const neuralSymptoms = {
    TriageSymptom.unconsciousness,
    TriageSymptom.difficultyBreathing,
    TriageSymptom.droopingEyelids,
  };
  final int neuralCount =
      symptoms.where(neuralSymptoms.contains).length;
  final bool neuralOverride = neuralCount >= 2;

  final TriageRisk risk;
  if (neuralOverride || rawScore >= 65) {
    risk = TriageRisk.critical;
  } else if (rawScore >= 30) {
    risk = TriageRisk.high;
  } else if (rawScore >= 10) {
    risk = TriageRisk.moderate;
  } else {
    risk = TriageRisk.low;
  }

  return TriageResult(
    symptoms: Set.unmodifiable(symptoms),
    score: rawScore.clamp(0, 100),
    risk: risk,
    calculatedAt: DateTime.now(),
  );
}
