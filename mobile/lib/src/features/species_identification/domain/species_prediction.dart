class SpeciesCandidate {
  const SpeciesCandidate({
    required this.speciesId,
    required this.commonNames,
    required this.modelScore,
    required this.regionalScore,
    required this.recorded,
    required this.medicalSignificance,
  });

  final String speciesId;
  final Map<String, String> commonNames;
  final double modelScore;
  final double regionalScore;
  final bool recorded;
  final String medicalSignificance;

  String get badge =>
      recorded ? 'Recorded in your region' : 'Not commonly recorded here';
}

class SpeciesPrediction {
  const SpeciesPrediction({
    required this.abstained,
    required this.modelScore,
    required this.candidates,
    required this.topPredictionRecorded,
  });

  final bool abstained;
  final double modelScore;
  final List<SpeciesCandidate> candidates;
  final bool topPredictionRecorded;

  bool get lessReliable => !topPredictionRecorded;
}

bool shouldAbstain({
  required double modelScore,
  required double topTwoMargin,
  required double confidenceThreshold,
  required double minimumMargin,
  required bool topIsNotSnake,
}) =>
    topIsNotSnake ||
    modelScore < confidenceThreshold ||
    topTwoMargin < minimumMargin;
