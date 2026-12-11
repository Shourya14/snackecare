"""Advisory regional re-ranking; confidence/abstention remains model-only."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Mapping, Sequence

BIG_FOUR = frozenset({"naja_naja", "bungarus_caeruleus", "daboia_russelii", "echis_carinatus"})
BASE_PRIOR = 0.5
COUNT_SMOOTHING = 20.0
MINIMUM_PRIOR = 0.25
BIG_FOUR_FLOOR = 0.8


@dataclass(frozen=True)
class RankedCandidate:
    species_id: str
    model_probability: float
    regional_score: float
    normalized_score: float
    recorded: bool
    badge: str


def regional_prior(species_id: str, occurrence_count: int, recorded: bool) -> float:
    """Smoothed count prior with universal and Big Four floors."""
    if occurrence_count < 0:
        raise ValueError("occurrence_count cannot be negative")
    observed = occurrence_count / (occurrence_count + COUNT_SMOOTHING) if occurrence_count else 0.0
    prior = max(MINIMUM_PRIOR, BASE_PRIOR + observed * 0.5) if recorded else MINIMUM_PRIOR
    if species_id in BIG_FOUR:
        prior = max(prior, BIG_FOUR_FLOOR)
    return min(1.0, prior)


def rerank(
    predictions: Sequence[tuple[str, float]],
    occurrences: Mapping[str, int],
    recorded_species: frozenset[str],
    *,
    calibrated_confidence: float,
    abstain_threshold: float,
    top_two_margin: float = 1.0,
    minimum_margin: float = 0.0,
) -> tuple[bool, list[RankedCandidate]]:
    """Return model-only abstention and a regional ordering with normalized scores."""
    if any(probability < 0 or probability > 1 for _, probability in predictions):
        raise ValueError("model probabilities must be between zero and one")
    abstain = calibrated_confidence < abstain_threshold or top_two_margin < minimum_margin
    scored = [
        (species, probability, probability * regional_prior(species, occurrences.get(species, 0), species in recorded_species))
        for species, probability in predictions
    ]
    total = sum(score for _, _, score in scored) or 1.0
    ranked = sorted(scored, key=lambda item: item[2], reverse=True)
    return abstain, [
        RankedCandidate(
            species_id=species,
            model_probability=probability,
            regional_score=score,
            normalized_score=score / total,
            recorded=species in recorded_species,
            badge="Recorded in your region" if species in recorded_species else "Not commonly recorded here",
        )
        for species, probability, score in ranked
    ]
