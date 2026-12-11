import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/keyword_mapper.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';

void main() {
  group('TriageEngine scoring & rules', () {
    test('Empty symptoms yield LOW risk score 0', () {
      final result = calculateTriageRisk({});
      expect(result.risk, TriageRisk.low);
      expect(result.score, 0);
      expect(result.dos, isNotEmpty);
    });

    test('Critical neurotoxic symptoms yield CRITICAL risk', () {
      // Difficulty breathing (35) + Drooping eyelids (30) = 65 -> CRITICAL
      final result = calculateTriageRisk({
        TriageSymptom.difficultyBreathing,
        TriageSymptom.droopingEyelids,
      });
      expect(result.risk, TriageRisk.critical);
      expect(result.score, 65);
    });

    test('Unconsciousness alone yields HIGH or CRITICAL based on weight', () {
      // Unconsciousness has weight 40 -> score 40 >= 30 -> HIGH
      final result = calculateTriageRisk({TriageSymptom.unconsciousness});
      expect(result.risk, TriageRisk.high);
      expect(result.score, 40);
    });

    test('Multiple moderate symptoms combine to HIGH or CRITICAL', () {
      // Severe bleeding (25) + Spreading swelling (15) + Vomiting (10) = 50 -> HIGH
      final result = calculateTriageRisk({
        TriageSymptom.severeBleedingOrBruising,
        TriageSymptom.spreadingSwelling,
        TriageSymptom.vomiting,
      });
      expect(result.risk, TriageRisk.high);
      expect(result.score, 50);
    });

    test('Mild local symptoms yield LOW or MODERATE risk', () {
      // Pain at bite (5) + Unknown snake (8) = 13 -> MODERATE
      final result = calculateTriageRisk({
        TriageSymptom.painAtBiteSite,
        TriageSymptom.unknownSnake,
      });
      expect(result.risk, TriageRisk.moderate);
      expect(result.score, 13);
    });

    test('All symptoms cap at 100 max score', () {
      final result = calculateTriageRisk(TriageSymptom.values.toSet());
      expect(result.risk, TriageRisk.critical);
      expect(result.score, lessThanOrEqualTo(100));
      expect(result.score, greaterThanOrEqualTo(65));
    });
  });

  group('KeywordMapper transcript parsing', () {
    test('Detects difficulty breathing from phrases', () {
      final detected = parseTranscript("Patient says he can't breathe and is gasping");
      expect(detected, contains(TriageSymptom.difficultyBreathing));
    });

    test('Detects drooping eyelids from phrases', () {
      final detected = parseTranscript("Her eyelids are dropping and she has double vision");
      expect(detected, contains(TriageSymptom.droopingEyelids));
    });

    test('Detects unconsciousness from phrases', () {
      final detected = parseTranscript("He passed out and is not responding");
      expect(detected, contains(TriageSymptom.unconsciousness));
    });

    test('Detects severe bleeding and swelling', () {
      final detected = parseTranscript("There is severe bleeding and swelling spreading fast");
      expect(detected, contains(TriageSymptom.severeBleedingOrBruising));
      expect(detected, contains(TriageSymptom.spreadingSwelling));
    });

    test('Detects vomiting, pain, and unknown snake', () {
      final detected = parseTranscript("The bite hurts a lot, feeling sick and threw up, didn't see the snake");
      expect(detected, contains(TriageSymptom.painAtBiteSite));
      expect(detected, contains(TriageSymptom.vomiting));
      expect(detected, contains(TriageSymptom.unknownSnake));
    });

    test('Returns empty set for unrelated speech', () {
      final detected = parseTranscript("Hello, we are walking in the garden on a sunny morning");
      expect(detected, isEmpty);
    });
  });
}
