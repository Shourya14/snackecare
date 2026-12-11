"""Train, calibrate, evaluate, and export the on-device MobileNetV3 classifier."""
from __future__ import annotations

import argparse
import hashlib
import json
import random
import subprocess
from pathlib import Path

import numpy as np
import pandas as pd
import tensorflow as tf
from sklearn.metrics import accuracy_score, confusion_matrix, precision_recall_fscore_support, top_k_accuracy_score
from sklearn.utils.class_weight import compute_class_weight
from region_prior import regional_prior

SEED = 20261205
IMAGE_SIZE = 224
BIG_FOUR = {"naja_naja", "bungarus_caeruleus", "daboia_russelii", "echis_carinatus"}


def make_dataset(rows: pd.DataFrame, labels: dict[str, int], *, training: bool) -> tf.data.Dataset:
    paths = rows["image_path"].astype(str).tolist()
    targets = rows["species"].map(labels).astype("int32").to_numpy()
    dataset = tf.data.Dataset.from_tensor_slices((paths, targets))

    def load(path: tf.Tensor, target: tf.Tensor) -> tuple[tf.Tensor, tf.Tensor]:
        content = tf.io.read_file(path)
        image = tf.io.decode_image(content, channels=3, expand_animations=False)
        image.set_shape((None, None, 3))
        shape = tf.shape(image)
        side = tf.minimum(shape[0], shape[1])
        offset_y = (shape[0] - side) // 2
        offset_x = (shape[1] - side) // 2
        image = tf.image.crop_to_bounding_box(image, offset_y, offset_x, side, side)
        image = tf.image.resize(image, (IMAGE_SIZE, IMAGE_SIZE))
        return image, target

    dataset = dataset.map(load, num_parallel_calls=tf.data.AUTOTUNE)
    if training:
        augment = tf.keras.Sequential([
            tf.keras.layers.RandomFlip("horizontal"),
            tf.keras.layers.RandomRotation(0.08),
            tf.keras.layers.RandomZoom(0.12),
            tf.keras.layers.RandomContrast(0.15),
            tf.keras.layers.RandomBrightness(0.18),
        ])
        dataset = dataset.shuffle(min(len(paths), 4096), seed=SEED, reshuffle_each_iteration=True)
        dataset = dataset.map(lambda x, y: (augment(x, training=True), y), num_parallel_calls=tf.data.AUTOTUNE)
    return dataset.batch(32).prefetch(tf.data.AUTOTUNE)


def expected_calibration_error(probabilities: np.ndarray, labels: np.ndarray, bins: int = 15) -> float:
    confidence = probabilities.max(axis=1)
    correct = probabilities.argmax(axis=1) == labels
    error = 0.0
    for lower in np.linspace(0.0, 1.0, bins, endpoint=False):
        upper = lower + 1.0 / bins
        mask = (confidence >= lower) & (confidence < upper if upper < 1 else confidence <= 1.0)
        if mask.any():
            error += mask.mean() * abs(float(correct[mask].mean()) - float(confidence[mask].mean()))
    return error


def fit_temperature(logits: np.ndarray, labels: np.ndarray) -> float:
    temperatures = np.exp(np.linspace(np.log(0.25), np.log(5.0), 80))
    losses = []
    for temperature in temperatures:
        scaled = logits / temperature
        log_probs = scaled - np.logaddexp.reduce(scaled, axis=1, keepdims=True)
        losses.append(float(-log_probs[np.arange(len(labels)), labels].mean()))
    return float(temperatures[int(np.argmin(losses))])


def choose_abstain_threshold(probabilities: np.ndarray, labels: np.ndarray, minimum_selective_accuracy: float = 0.95) -> float:
    confidence = probabilities.max(axis=1)
    correct = probabilities.argmax(axis=1) == labels
    for threshold in np.linspace(0.5, 0.999, 500):
        selected = confidence >= threshold
        if selected.any() and float(correct[selected].mean()) >= minimum_selective_accuracy:
            return float(threshold)
    return 1.0


def choose_abstain_policy(probabilities: np.ndarray, labels: np.ndarray, minimum_selective_accuracy: float = 0.95) -> tuple[float, float]:
    ordered = np.sort(probabilities, axis=1)
    confidence = ordered[:, -1]
    margin = ordered[:, -1] - ordered[:, -2]
    correct = probabilities.argmax(axis=1) == labels
    best = (1.0, 1.0)
    best_coverage = 0.0
    for threshold in np.linspace(0.2, 1.0, 81):
        for minimum_margin in np.linspace(0.0, 0.8, 41):
            selected = (confidence >= threshold) & (margin >= minimum_margin)
            if selected.any() and float(correct[selected].mean()) >= minimum_selective_accuracy and float(selected.mean()) > best_coverage:
                best = (float(threshold), float(minimum_margin))
                best_coverage = float(selected.mean())
    return best


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def export_tflite(model: tf.keras.Model, path: Path) -> None:
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    # Keep float32 weights to preserve inference parity with the evaluated Keras model.
    # Float16 post-training conversion produced a materially larger logit error on this dataset.
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(converter.convert())


def export_onnx(model: tf.keras.Model, path: Path) -> None:
    import tf2onnx

    signature = [tf.TensorSpec((1, IMAGE_SIZE, IMAGE_SIZE, 3), tf.float32, name="image")]

    @tf.function(input_signature=signature)
    def infer(images: tf.Tensor) -> tf.Tensor:
        return model(images, training=False)

    path.parent.mkdir(parents=True, exist_ok=True)
    tf2onnx.convert.from_function(
        infer,
        input_signature=signature,
        opset=17,
        output_path=str(path),
    )


def make_label_data(labels: list[str], metadata: dict[str, dict[str, object]], *, model_version: str, temperature: float, abstain_threshold: float, minimum_margin: float) -> dict[str, object]:
    return {
        "model_version": model_version,
        "input_size": IMAGE_SIZE,
        "temperature": temperature,
        "abstain_threshold": abstain_threshold,
        "minimum_margin": minimum_margin,
        "labels": [
            {
                "index": index,
                "species_id": name,
                "common_names": metadata.get(name, {}).get("common_names", {}),
                "medical_significance": metadata.get(name, {}).get("medical_significance", "not_reviewed"),
            }
            for index, name in enumerate(labels)
        ],
    }


def verify_parity(model: tf.keras.Model, tflite_path: Path, batch: np.ndarray, tolerance: float = 0.06) -> float:
    interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
    interpreter.allocate_tensors()
    input_detail, output_detail = interpreter.get_input_details()[0], interpreter.get_output_details()[0]
    errors = []
    for sample in batch:
        expected = model(sample[None], training=False).numpy()[0]
        interpreter.set_tensor(input_detail["index"], sample[None].astype(input_detail["dtype"]))
        interpreter.invoke()
        actual = interpreter.get_tensor(output_detail["index"])[0]
        errors.append(float(np.max(np.abs(expected - actual))))
    maximum_error = max(errors, default=0.0)
    if maximum_error > tolerance:
        raise ValueError(f"TFLite parity error {maximum_error:.4f} exceeds {tolerance:.4f}")
    return maximum_error


def verify_onnx_parity(model: tf.keras.Model, onnx_path: Path, batch: np.ndarray, tolerance: float = 0.06) -> float:
    import onnxruntime as ort

    session = ort.InferenceSession(str(onnx_path), providers=["CPUExecutionProvider"])
    input_name = session.get_inputs()[0].name
    errors = []
    for sample in batch:
        expected = model(sample[None], training=False).numpy()[0]
        actual = session.run(None, {input_name: sample[None].astype(np.float32)})[0][0]
        errors.append(float(np.max(np.abs(expected - actual))))
    maximum_error = max(errors, default=0.0)
    if maximum_error > tolerance:
        raise ValueError(f"ONNX parity error {maximum_error:.4f} exceeds {tolerance:.4f}")
    return maximum_error


def evaluate_region_priors(probabilities: np.ndarray, targets: np.ndarray, labels: dict[str, int], region_dir: Path) -> dict[str, object]:
    """Compare model-only and regional ordering on held-out examples for each pack."""
    results: dict[str, object] = {}
    for pack_path in sorted(region_dir.glob("*.json")) if region_dir.exists() else []:
        pack = json.loads(pack_path.read_text(encoding="utf-8"))
        # The generated picker index is a JSON list, not a region pack.
        if not isinstance(pack, dict):
            continue
        if not pack.get("species"):
            results[pack_path.stem] = {"status": "not_evaluated_empty_region_pack"}
            continue
        counts = {item["species_id"]: int(item.get("occurrence_count", 0)) for item in pack["species"]}
        recorded = {item["species_id"] for item in pack["species"] if item.get("status") == "recorded"}
        weights = np.array([regional_prior(name, counts.get(name, 0), name in recorded) for name, _ in sorted(labels.items(), key=lambda pair: pair[1])])
        adjusted = probabilities * weights[None, :]
        adjusted /= np.maximum(adjusted.sum(axis=1, keepdims=True), 1e-12)
        predictions = adjusted.argmax(axis=1)
        _, recall, _, _ = precision_recall_fscore_support(targets, predictions, labels=list(range(len(labels))), zero_division=0)
        results[pack_path.stem] = {
            "status": "evaluated",
            "sample_count": int(len(targets)),
            "top1_accuracy_without_prior": float(accuracy_score(targets, probabilities.argmax(axis=1))),
            "top1_accuracy_with_prior": float(accuracy_score(targets, predictions)),
            "per_class_recall_with_prior": {name: float(recall[index]) for name, index in labels.items()},
            "big_four_recall_with_prior": {name: float(recall[labels[name]]) for name in sorted(BIG_FOUR)},
            "big_four_recall_without_prior": {name: float((probabilities[targets == labels[name]].argmax(axis=1) == labels[name]).mean()) if np.any(targets == labels[name]) else None for name in sorted(BIG_FOUR)},
            "region_pack": pack_path.name,
            "note": "Held-out split is reportable only if its examples represent this region; inspect per-class support before interpreting.",
        }
    return results


def train(
    manifest_path: Path,
    metadata_path: Path,
    output_dir: Path,
    region_dir: Path,
    architecture: str = "MobileNetV3Small",
    head_epochs: int = 12,
    finetune_epochs: int = 8,
) -> dict[str, object]:
    random.seed(SEED)
    np.random.seed(SEED)
    tf.random.set_seed(SEED)
    manifest = pd.read_csv(manifest_path).fillna("")
    if not {"image_path", "species", "split", "observer_id", "observation_id"}.issubset(manifest.columns):
        raise ValueError("run data/prepare_manifest.py first")
    labels_list = sorted(manifest.loc[manifest["split"] == "train", "species"].unique().tolist())
    if "other_snake" not in labels_list or not BIG_FOUR.issubset(set(labels_list)):
        raise ValueError("training data must include an other_snake abstention class and all Big Four classes")
    labels = {name: index for index, name in enumerate(labels_list)}
    train_rows = manifest[manifest["split"] == "train"]
    validation_rows = manifest[manifest["split"] == "validation"]
    test_rows = manifest[manifest["split"] == "test"]
    if validation_rows.empty or test_rows.empty:
        raise ValueError("observer split must contain validation and test examples")
    if architecture not in {"MobileNetV3Small", "MobileNetV3Large", "EfficientNetV2B0"}:
        raise ValueError(f"unsupported architecture: {architecture}")
    backbone_factory = getattr(tf.keras.applications, architecture)
    backbone = backbone_factory(input_shape=(IMAGE_SIZE, IMAGE_SIZE, 3), include_top=False, include_preprocessing=True, weights="imagenet", pooling="avg")
    backbone.trainable = False
    inputs = tf.keras.Input(shape=(IMAGE_SIZE, IMAGE_SIZE, 3), dtype=tf.float32)
    features = backbone(inputs, training=False)
    features = tf.keras.layers.Dropout(0.25)(features)
    outputs = tf.keras.layers.Dense(len(labels_list), name="species_logits")(features)
    model = tf.keras.Model(inputs, outputs)
    model.compile(optimizer=tf.keras.optimizers.Adam(1e-3), loss=tf.keras.losses.SparseCategoricalCrossentropy(from_logits=True), metrics=["accuracy"])
    class_ids = train_rows["species"].map(labels).to_numpy()
    class_weights = compute_class_weight("balanced", classes=np.arange(len(labels)), y=class_ids)
    model.fit(make_dataset(train_rows, labels, training=True), validation_data=make_dataset(validation_rows, labels, training=False), epochs=head_epochs, class_weight={i: float(w) for i, w in enumerate(class_weights)}, callbacks=[tf.keras.callbacks.EarlyStopping(patience=3, restore_best_weights=True)])
    backbone.trainable = True
    for layer in backbone.layers[:-25]:
        layer.trainable = False
    model.compile(optimizer=tf.keras.optimizers.Adam(1e-5), loss=tf.keras.losses.SparseCategoricalCrossentropy(from_logits=True), metrics=["accuracy"])
    model.fit(make_dataset(train_rows, labels, training=True), validation_data=make_dataset(validation_rows, labels, training=False), epochs=finetune_epochs, class_weight={i: float(w) for i, w in enumerate(class_weights)}, callbacks=[tf.keras.callbacks.EarlyStopping(patience=2, restore_best_weights=True)])
    validation_logits = model.predict(make_dataset(validation_rows, labels, training=False), verbose=0)
    validation_targets = validation_rows["species"].map(labels).to_numpy()
    temperature = fit_temperature(validation_logits, validation_targets)
    validation_probs = tf.nn.softmax(validation_logits / temperature, axis=1).numpy()
    abstain_threshold, minimum_margin = choose_abstain_policy(validation_probs, validation_targets)
    test_logits = model.predict(make_dataset(test_rows, labels, training=False), verbose=0)
    test_targets = test_rows["species"].map(labels).to_numpy()
    test_probs = tf.nn.softmax(test_logits / temperature, axis=1).numpy()
    for species_id in BIG_FOUR:
        if not (test_rows["species"] == species_id).any():
            raise ValueError(f"observer-held-out test data has no examples for Big Four class {species_id}")
    predictions = test_probs.argmax(axis=1)
    precision, recall, f1, support = precision_recall_fscore_support(test_targets, predictions, labels=list(range(len(labels))), zero_division=0)
    big_four_recalls = {name: float(recall[labels[name]]) for name in sorted(BIG_FOUR)}
    metrics = {
        "architecture": architecture,
        "top1_accuracy": float(accuracy_score(test_targets, predictions)),
        "top3_accuracy": float(top_k_accuracy_score(test_targets, test_probs, k=min(3, len(labels)), labels=np.arange(len(labels)))),
        "per_class": {name: {"precision": float(precision[index]), "recall": float(recall[index]), "f1": float(f1[index]), "support": int(support[index])} for name, index in labels.items()},
        "big_four_recall": big_four_recalls,
        "non_snake_negative_examples_present": "not_a_snake" in labels,
        "confusion_matrix": confusion_matrix(test_targets, predictions, labels=np.arange(len(labels))).tolist(),
        "expected_calibration_error": expected_calibration_error(test_probs, test_targets),
        "temperature": temperature,
        "abstain_threshold": abstain_threshold,
        "seed": SEED,
    }
    metrics["regional_prior_evaluation"] = evaluate_region_priors(test_probs, test_targets, labels, region_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    model_path = output_dir / "species_model.tflite"
    export_tflite(model, model_path)
    onnx_path = output_dir / "species_model.onnx"
    export_onnx(model, onnx_path)
    sample_batch, _ = next(iter(make_dataset(test_rows.head(8), labels, training=False)))
    metrics["tflite_max_abs_error"] = verify_parity(model, model_path, sample_batch.numpy())
    metrics["onnx_max_abs_error"] = verify_onnx_parity(model, onnx_path, sample_batch.numpy())
    model_version = f"snakecare-{pd.Timestamp.utcnow().strftime('%Y%m%d')}-{_sha256(manifest_path)[:8]}"
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    label_data = make_label_data(labels_list, metadata, model_version=model_version, temperature=temperature, abstain_threshold=abstain_threshold, minimum_margin=minimum_margin)
    (output_dir / "labels.json").write_text(json.dumps(label_data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (output_dir / "metrics.json").write_text(json.dumps(metrics, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    commit = subprocess.run(["git", "rev-parse", "HEAD"], capture_output=True, text=True, check=False).stdout.strip() or "unknown"
    negative_note = "The training set contains no non-snake negative class; the model does not determine whether an image contains a snake." if "not_a_snake" not in labels else "The not_a_snake class is an image-domain aid, not a medical assessment."
    model_card = f"# Model card\n\nVersion: {model_version}\n\nArchitecture: {architecture}\n\nSeed: {SEED}\n\nManifest SHA-256: {_sha256(manifest_path)}\n\nGit commit: {commit}\n\nTrained weights use only the manifest's license-allowlisted source images. This model is advisory and is not clinically validated. {negative_note}\n\nTop-1: {metrics['top1_accuracy']:.4f}; Top-3: {metrics['top3_accuracy']:.4f}; ECE: {metrics['expected_calibration_error']:.4f}.\n\nBig Four recall: {json.dumps(big_four_recalls)}\n"
    (output_dir / "MODEL_CARD.md").write_text(model_card, encoding="utf-8")
    attribution_columns = ["scientific_name", "license", "author", "source_url", "observation_id", "photo_id"]
    manifest.loc[:, [column for column in attribution_columns if column in manifest]].drop_duplicates().to_csv(
        output_dir / "training_attribution.csv", index=False
    )
    return metrics


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", type=Path, default=Path("data/processed/manifest.csv"))
    parser.add_argument("--metadata", type=Path, default=Path("data/metadata.json"))
    parser.add_argument("--output", type=Path, default=Path("artifacts"))
    parser.add_argument("--regions", type=Path, default=Path("regions"))
    parser.add_argument("--architecture", choices=["MobileNetV3Small", "MobileNetV3Large", "EfficientNetV2B0"], default="MobileNetV3Small")
    parser.add_argument("--head-epochs", type=int, default=12)
    parser.add_argument("--finetune-epochs", type=int, default=8)
    args = parser.parse_args()
    train(args.manifest, args.metadata, args.output, args.regions, args.architecture, args.head_epochs, args.finetune_epochs)
