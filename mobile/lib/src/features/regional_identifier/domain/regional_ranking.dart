import 'dart:math' as math;

const Set<String> bigFourSpeciesIds = <String>{
  'naja_naja',
  'bungarus_caeruleus',
  'daboia_russelii',
  'echis_carinatus',
};

double regionalPrior(String speciesId, int occurrenceCount, bool recorded) {
  if (occurrenceCount < 0) throw ArgumentError.value(occurrenceCount);
  final smoothed =
      occurrenceCount == 0 ? 0.0 : occurrenceCount / (occurrenceCount + 20.0);
  var prior =
      recorded ? (0.5 + 0.5 * smoothed).clamp(0.25, 1.0).toDouble() : 0.25;
  if (bigFourSpeciesIds.contains(speciesId)) prior = prior < 0.8 ? 0.8 : prior;
  return prior;
}

List<double> calibratedSoftmax(List<double> logits, double temperature) {
  if (temperature <= 0 || logits.isEmpty)
    throw ArgumentError('Invalid logits or temperature');
  final scaled = logits.map((value) => value / temperature).toList();
  final maxLogit = scaled.reduce((a, b) => a > b ? a : b);
  final exponents = scaled.map((value) => math.exp(value - maxLogit)).toList();
  final total = exponents.reduce((a, b) => a + b);
  return exponents.map((value) => value / total).toList();
}
