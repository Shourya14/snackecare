from region_prior import BIG_FOUR, BIG_FOUR_FLOOR, regional_prior, rerank


def test_big_four_keep_floor_even_without_occurrence_records() -> None:
    for species in BIG_FOUR:
        assert regional_prior(species, 0, False) >= BIG_FOUR_FLOOR


def test_unrecorded_species_keep_a_nonzero_floor() -> None:
    assert regional_prior("species_x", 0, False) > 0


def test_regional_reordering_does_not_change_abstain_decision() -> None:
    predictions = [("species_x", 0.40), ("bungarus_caeruleus", 0.39)]
    abstain, ranked = rerank(predictions, {"species_x": 100}, frozenset({"species_x"}), calibrated_confidence=0.40, abstain_threshold=0.55)
    assert abstain
    assert ranked[0].species_id == "species_x"


def test_region_scores_are_renormalized_and_keep_badges() -> None:
    _, ranked = rerank([("x", 0.6), ("y", 0.4)], {}, frozenset({"y"}), calibrated_confidence=0.8, abstain_threshold=0.5)
    assert abs(sum(candidate.normalized_score for candidate in ranked) - 1.0) < 1e-9
    assert {candidate.badge for candidate in ranked} == {"Recorded in your region", "Not commonly recorded here"}
