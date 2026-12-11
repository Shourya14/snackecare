/// Keyword-to-symptom mapper for on-device speech transcript parsing.
///
/// ──────────────────────────────────────────────────────────────────────────────
/// FIRST PASS — keyword list per symptom
/// (Clearly marked as v1; expand the lists to improve recall.)
///
/// To add more keywords: just append strings to the relevant list.
/// All matching is case-insensitive, substring-based.
///
/// ── difficultyBreathing ─────────────────────────────────────────────────────
///   "can't breathe", "cannot breathe", "hard to breathe", "difficulty breathing",
///   "struggling to breathe", "short of breath", "no breath", "breathless",
///   "choking", "breathing difficulty", "gasping", "suffocating", "wheezing",
///   "airways", "unable to breathe"
///
/// ── droopingEyelids ──────────────────────────────────────────────────────────
///   "drooping eyelids", "eyes drooping", "heavy eyelids", "eyelids dropping",
///   "can't open eyes", "cannot open eyes", "ptosis", "blurry vision",
///   "eyes closing", "vision blurry", "double vision", "seeing double",
///   "eyes are drooping", "eyelid drooping"
///
/// ── unconsciousness ──────────────────────────────────────────────────────────
///   "unconscious", "not responding", "not conscious", "passed out",
///   "collapsed", "not waking", "fainted", "unresponsive", "no response",
///   "blacked out", "knocked out", "loss of consciousness", "losing consciousness",
///   "fell unconscious", "won't wake up"
///
/// ── severeBleedingOrBruising ─────────────────────────────────────────────────
///   "bleeding", "blood", "bruising", "bruised", "hemorrhage", "haemorrhage",
///   "severe bleeding", "lots of blood", "bleeding a lot", "blood coming out",
///   "skin turning black", "dark skin around bite", "internal bleeding",
///   "clotting", "wounds bleeding"
///
/// ── vomiting ─────────────────────────────────────────────────────────────────
///   "vomiting", "vomited", "throwing up", "threw up", "nausea", "nauseous",
///   "feel sick", "feeling sick", "wants to vomit", "puking", "puke",
///   "stomach pain", "stomach ache", "abdominal pain"
///
/// ── spreadingSwelling ────────────────────────────────────────────────────────
///   "swelling", "swollen", "swelled", "spreading", "getting bigger",
///   "growing", "tissue swelling", "limb swelling", "foot swelling",
///   "arm swelling", "leg swelling", "inflammation", "inflamed",
///   "getting worse", "spreading fast"
///
/// ── painAtBiteSite ───────────────────────────────────────────────────────────
///   "pain", "hurts", "burning", "stinging", "painful", "aching",
///   "bite hurts", "bite site pain", "sharp pain", "throbbing",
///   "tingling", "numbness", "numb", "bite is painful"
///
/// ── unknownSnake ─────────────────────────────────────────────────────────────
///   "don't know the snake", "unknown snake", "didn't see the snake",
///   "couldn't identify", "can't identify", "not sure what snake",
///   "no idea what snake", "couldn't see", "unsure of snake",
///   "random snake", "some snake", "don't know which snake"
///
/// ──────────────────────────────────────────────────────────────────────────────
library keyword_mapper;

import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';

/// The complete keyword table — one entry per symptom.
///
/// All strings are lower-cased for matching. Matching is substring-based,
/// meaning "can't breathe" matches any transcript containing that phrase.
const Map<TriageSymptom, List<String>> kSymptomKeywords = {
  TriageSymptom.difficultyBreathing: [
    "can't breathe",
    "cannot breathe",
    "hard to breathe",
    "difficulty breathing",
    "struggling to breathe",
    "short of breath",
    "no breath",
    "breathless",
    "choking",
    "breathing difficulty",
    "gasping",
    "suffocating",
    "wheezing",
    "airways",
    "unable to breathe",
  ],
  TriageSymptom.droopingEyelids: [
    "drooping eyelids",
    "eyes drooping",
    "heavy eyelids",
    "eyelids dropping",
    "can't open eyes",
    "cannot open eyes",
    "ptosis",
    "blurry vision",
    "eyes closing",
    "vision blurry",
    "double vision",
    "seeing double",
    "eyes are drooping",
    "eyelid drooping",
  ],
  TriageSymptom.unconsciousness: [
    "unconscious",
    "not responding",
    "not conscious",
    "passed out",
    "collapsed",
    "not waking",
    "fainted",
    "unresponsive",
    "no response",
    "blacked out",
    "knocked out",
    "loss of consciousness",
    "losing consciousness",
    "fell unconscious",
    "won't wake up",
  ],
  TriageSymptom.severeBleedingOrBruising: [
    "bleeding",
    "blood",
    "bruising",
    "bruised",
    "hemorrhage",
    "haemorrhage",
    "severe bleeding",
    "lots of blood",
    "bleeding a lot",
    "blood coming out",
    "skin turning black",
    "dark skin around bite",
    "internal bleeding",
    "clotting",
    "wounds bleeding",
  ],
  TriageSymptom.vomiting: [
    "vomiting",
    "vomited",
    "throwing up",
    "threw up",
    "nausea",
    "nauseous",
    "feel sick",
    "feeling sick",
    "wants to vomit",
    "puking",
    "puke",
    "stomach pain",
    "stomach ache",
    "abdominal pain",
  ],
  TriageSymptom.spreadingSwelling: [
    "swelling",
    "swollen",
    "swelled",
    "spreading",
    "getting bigger",
    "growing",
    "tissue swelling",
    "limb swelling",
    "foot swelling",
    "arm swelling",
    "leg swelling",
    "inflammation",
    "inflamed",
    "getting worse",
    "spreading fast",
  ],
  TriageSymptom.painAtBiteSite: [
    "pain",
    "hurts",
    "burning",
    "stinging",
    "painful",
    "aching",
    "bite hurts",
    "bite site pain",
    "sharp pain",
    "throbbing",
    "tingling",
    "numbness",
    "numb",
    "bite is painful",
  ],
  TriageSymptom.unknownSnake: [
    "don't know the snake",
    "unknown snake",
    "didn't see the snake",
    "couldn't identify",
    "can't identify",
    "not sure what snake",
    "no idea what snake",
    "couldn't see",
    "unsure of snake",
    "random snake",
    "some snake",
    "don't know which snake",
  ],
};

/// Parses [transcript] and returns the set of [TriageSymptom]s whose keyword
/// list contains at least one match (substring, case-insensitive).
///
/// This is a **first-pass** implementation — expand [kSymptomKeywords] to
/// improve recall without changing this function.
Set<TriageSymptom> parseTranscript(String transcript) {
  final lower = transcript.toLowerCase();
  final matched = <TriageSymptom>{};
  for (final entry in kSymptomKeywords.entries) {
    for (final keyword in entry.value) {
      if (lower.contains(keyword)) {
        matched.add(entry.key);
        break; // one hit per symptom is enough
      }
    }
  }
  return matched;
}
