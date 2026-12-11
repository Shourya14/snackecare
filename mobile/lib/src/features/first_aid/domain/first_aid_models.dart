import 'package:flutter/material.dart';

/// Bundled First Aid Step Model.
class FirstAidStep {
  const FirstAidStep({
    required this.stepNumber,
    required this.title,
    required this.description,
    required this.icon,
    this.isProhibited = false,
    this.badgeText,
  });

  final int stepNumber;
  final String title;
  final String description;
  final IconData icon;
  final bool isProhibited;
  final String? badgeText;
}

/// Static Bundled Snakebite First Aid Protocol Content.
///
/// Bundled directly inside the application for 100% offline availability.
/// Based on World Health Organization (WHO) Guidelines for the Clinical
/// Management of Snakebites.
const List<FirstAidStep> kDefaultFirstAidSteps = [
  FirstAidStep(
    stepNumber: 1,
    title: 'Keep the person calm & still',
    description:
        'Restricts venom spread. Movement increases circulation and accelerates venom absorption into the lymphatic and bloodstream channels.',
    icon: Icons.self_improvement,
  ),
  FirstAidStep(
    stepNumber: 2,
    title: 'Immobilize the affected limb',
    description:
        'Keep the bitten limb below heart level. Secure loosely with a splint or bandage to minimize unintentional muscle contraction.',
    icon: Icons.accessibility_new,
  ),
  FirstAidStep(
    stepNumber: 3,
    title: 'Remove tight items & rings',
    description:
        'Prevents severe swelling trauma. Remove rings, bracelets, watches, and tight footwear before edema develops.',
    icon: Icons.watch,
  ),
  FirstAidStep(
    stepNumber: 4,
    title: 'Do NOT cut, suck, or apply ice',
    description:
        'PROHIBITED: Cutting worsens hemorrhage, sucking introduces oral bacteria, and ice causes severe tissue necrosis. Avoid tourniquets.',
    icon: Icons.dangerous,
    isProhibited: true,
  ),
  FirstAidStep(
    stepNumber: 5,
    title: 'Get to hospital immediately',
    description:
        'Professional antivenom is the only validated clinical cure. Transport the patient as quickly and smoothly as possible.',
    icon: Icons.local_hospital,
  ),
];

/// Clinical Advice / Directive
const String kFirstAidClinicalAdvice =
    'Remember: First aid is not a substitute for professional medical treatment. Only antivenom reverses systemic envenomation.';
