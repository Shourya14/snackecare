import numpy as np

import tensorflow as tf

from train import choose_abstain_policy, expected_calibration_error, export_tflite, fit_temperature, make_label_data, verify_parity


def test_abstain_policy_requires_confidence_and_margin() -> None:
    probs = np.asarray([[0.96, 0.02, 0.02], [0.52, 0.48, 0.0], [0.30, 0.35, 0.35]])
    labels = np.asarray([0, 1, 2])
    confidence, margin = choose_abstain_policy(probs, labels, minimum_selective_accuracy=1.0)
    assert 0.0 <= confidence <= 1.0
    assert 0.0 <= margin <= 0.8


def test_temperature_and_ece_are_bounded() -> None:
    logits = np.asarray([[4.0, 1.0], [0.5, 2.0], [3.0, 0.1]])
    labels = np.asarray([0, 1, 0])
    assert 0.25 <= fit_temperature(logits, labels) <= 5.0
    assert 0.0 <= expected_calibration_error(np.asarray([[0.8, 0.2], [0.4, 0.6]]), np.asarray([0, 1])) <= 1.0


def test_label_export_is_index_aligned() -> None:
    result = make_label_data(["naja_naja", "not_a_snake"], {"naja_naja": {"common_names": {"en": "Spectacled cobra"}}}, model_version="fixture", temperature=1.0, abstain_threshold=0.8, minimum_margin=0.2)
    assert [item["index"] for item in result["labels"]] == [0, 1]
    assert result["labels"][0]["common_names"]["en"] == "Spectacled cobra"


def test_small_tflite_model_matches_keras(tmp_path) -> None:
    inputs = tf.keras.Input(shape=(2,))
    outputs = tf.keras.layers.Dense(3)(inputs)
    model = tf.keras.Model(inputs, outputs)
    sample = np.asarray([[0.1, 0.2], [0.3, 0.4]], dtype=np.float32)
    path = tmp_path / "fixture.tflite"
    export_tflite(model, path)
    assert verify_parity(model, path, sample, tolerance=0.1) <= 0.1
