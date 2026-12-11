import 'package:flutter/foundation.dart';

/// The 3 distinct phases of the emergency calming breathing exercise.
enum BreathingPhase {
  breatheIn,
  hold,
  breatheOut;

  String get label {
    switch (this) {
      case BreathingPhase.breatheIn:
        return 'Breathe In';
      case BreathingPhase.hold:
        return 'Hold';
      case BreathingPhase.breatheOut:
        return 'Breathe Out';
    }
  }

  String get instruction {
    switch (this) {
      case BreathingPhase.breatheIn:
        return 'Inhale slowly through your nose. Keep resting still.';
      case BreathingPhase.hold:
        return 'Hold gently. Keeping heart rate low slows venom absorption.';
      case BreathingPhase.breatheOut:
        return 'Exhale softly through your mouth. You are safe.';
    }
  }

  int get durationSeconds => 4;
}

/// Abstract representation of a flashcard item in the sequence.
@immutable
abstract class FlashCardItem {
  const FlashCardItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.stepNumber,
  });

  final String id;
  final String title;
  final String subtitle;
  final int stepNumber;
}

/// Special first flashcard: Interactive 4-4-4 Heart Calmer Breathing Exercise.
class BreathingFlashCardItem extends FlashCardItem {
  const BreathingFlashCardItem({
    super.id = 'card-breathing',
    super.title = 'Lie Still & Breathe Calm',
    super.subtitle =
        'Venom travels through the lymph nodes with movement. Resting completely quiet slows down venom spread!',
    super.stepNumber = 1,
  });
}

/// Visual image flashcard bundled from the `flash card` / `assets/flash_cards` folder.
class ImageFlashCardItem extends FlashCardItem {
  const ImageFlashCardItem({
    required super.id,
    required super.title,
    required super.subtitle,
    required super.stepNumber,
    required this.assetPath,
    this.keyTakeaway,
    this.isWarning = false,
  });

  final String assetPath;
  final String? keyTakeaway;
  final bool isWarning;
}

/// Default list of all flashcards in sequence (Breathing Card + 6 Bundled Image Cards).
/// MOCKED/STATIC: Bundled static content for 100% offline access.
final List<FlashCardItem> kDefaultFlashCardSequence = [
  const BreathingFlashCardItem(),
  const ImageFlashCardItem(
    id: 'card-img-1',
    stepNumber: 2,
    title: 'Immobilize Bitten Limb',
    subtitle:
        'Keep the bitten limb below heart level. Secure loosely with a splint or bandage.',
    assetPath: 'assets/flash_cards/1.jpeg',
    keyTakeaway: 'DO NOT allow the patient to walk or move the affected limb.',
  ),
  const ImageFlashCardItem(
    id: 'card-img-2',
    stepNumber: 3,
    title: 'Remove Constrictive Items',
    subtitle:
        'Remove rings, watches, tight bracelets, bangles, and footwear before swelling occurs.',
    assetPath: 'assets/flash_cards/2.jpeg',
    keyTakeaway: 'Edema develops rapidly and tight items cause tissue necrosis.',
  ),
  const ImageFlashCardItem(
    id: 'card-img-3',
    stepNumber: 4,
    title: 'Prohibited Actions (Do NOT Cut or Suck)',
    subtitle:
        'NEVER cut, suck venom, apply ice, or use tight tourniquets. These worsen hemorrhage and limb loss.',
    assetPath: 'assets/flash_cards/3.jpeg',
    keyTakeaway: 'Harmful old myths cause severe complications and tissue death.',
    isWarning: true,
  ),
  const ImageFlashCardItem(
    id: 'card-img-4',
    stepNumber: 5,
    title: 'Pressure Bandaging Technique',
    subtitle:
        'Apply a broad crepe bandage with the tension of a snug sock from fingers/toes upwards.',
    assetPath: 'assets/flash_cards/4.jpeg',
    keyTakeaway: 'Bandage must be firm but never cut off arterial blood circulation.',
  ),
  const ImageFlashCardItem(
    id: 'card-img-5',
    stepNumber: 6,
    title: 'Safe Patient Positioning',
    subtitle:
        'Place patient in the recovery position if vomiting or drowsy. Keep airway clear.',
    assetPath: 'assets/flash_cards/5.jpeg',
    keyTakeaway: 'Ensures safe transport and prevents choking or aspiration.',
  ),
  const ImageFlashCardItem(
    id: 'card-img-6',
    stepNumber: 7,
    title: 'Immediate Hospital Antivenom Transit',
    subtitle:
        'Antivenom (ASV) is the only validated clinical cure. Transport immediately to nearest ASV hospital.',
    assetPath: 'assets/flash_cards/6.jpeg',
    keyTakeaway: 'Inform hospital in advance so the triage team prepares ASV.',
  ),
];
