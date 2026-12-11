from __future__ import annotations

import io
import json
import threading
from pathlib import Path

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps, UnidentifiedImageError


ROOT = Path(__file__).resolve().parents[4]
MODEL_PATH = ROOT / "ml" / "artifacts" / "india" / "bioclip2_snake_classifier.onnx"
LABELS_PATH = ROOT / "mobile" / "assets" / "species" / "bioclip2_labels.json"
METRICS_PATH = ROOT / "ml" / "artifacts" / "india" / "bioclip2_metrics.json"
MAX_IMAGE_BYTES = 8 * 1024 * 1024
_session: ort.InferenceSession | None = None
_labels: list[dict[str, object]] | None = None
_lock = threading.Lock()


class InvalidPhotoError(ValueError):
    pass


def _load_model() -> tuple[ort.InferenceSession, list[dict[str, object]]]:
    global _session, _labels
    if _session is not None and _labels is not None:
        return _session, _labels
    with _lock:
        if _session is None or _labels is None:
            if not MODEL_PATH.is_file() or not LABELS_PATH.is_file() or not METRICS_PATH.is_file():
                raise FileNotFoundError("BioCLIP2 model, label map, or metrics file is missing.")
            label_data = json.loads(LABELS_PATH.read_text(encoding="utf-8"))
            labels = label_data["labels"]
            metric_data = json.loads(METRICS_PATH.read_text(encoding="utf-8"))
            if label_data.get("class_mapping_status") != "provided_order_matches_metrics_classes":
                raise RuntimeError("BioCLIP2 class mapping has not been verified against the supplied metrics.")
            ordered_ids = [label.get("species_id") for label in labels]
            if ordered_ids != metric_data.get("classes"):
                raise RuntimeError("BioCLIP2 label order does not match the supplied metrics class order.")
            if [label.get("index") for label in labels] != list(range(len(labels))):
                raise RuntimeError("BioCLIP2 labels must have contiguous indices matching output order.")
            if len(set(ordered_ids)) != len(ordered_ids):
                raise RuntimeError("BioCLIP2 label map contains duplicate species IDs.")
            options = ort.SessionOptions()
            options.intra_op_num_threads = 4
            options.inter_op_num_threads = 1
            options.graph_optimization_level = ort.GraphOptimizationLevel.ORT_DISABLE_ALL
            session = ort.InferenceSession(
                str(MODEL_PATH),
                sess_options=options,
                providers=["CPUExecutionProvider"],
            )
            input_info = session.get_inputs()[0]
            if input_info.shape != [1, 3, 224, 224]:
                raise RuntimeError(f"Unexpected BioCLIP2 input shape: {input_info.shape}")
            if len(labels) != 40:
                raise RuntimeError(f"Expected 40 class labels, found {len(labels)}.")
            output_info = session.get_outputs()[0]
            if output_info.shape != [1, 40]:
                raise RuntimeError(f"Unexpected BioCLIP2 output shape: {output_info.shape}")
            _session, _labels = session, labels
    return _session, _labels


def _prepare_image(photo: bytes) -> np.ndarray:
    if not photo:
        raise InvalidPhotoError("Choose a photo before starting identification.")
    if len(photo) > MAX_IMAGE_BYTES:
        raise InvalidPhotoError("The selected photo must be 8 MB or smaller.")
    try:
        with Image.open(io.BytesIO(photo)) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")
    except (UnidentifiedImageError, OSError) as error:
        raise InvalidPhotoError("The selected photo could not be decoded.") from error
    if min(image.size) < 128:
        raise InvalidPhotoError("The photo is too small to assess clearly.")

    scale = 224 / min(image.size)
    resized = image.resize(
        (round(image.width * scale), round(image.height * scale)),
        Image.Resampling.BICUBIC,
    )
    left = (resized.width - 224) // 2
    top = (resized.height - 224) // 2
    pixels = np.asarray(
        resized.crop((left, top, left + 224, top + 224)), dtype=np.float32
    ) / 255.0
    return _normalize_hwc(pixels)


def _normalize_hwc(pixels: np.ndarray) -> np.ndarray:
    mean = np.asarray([0.48145466, 0.4578275, 0.40821073], dtype=np.float32)
    std = np.asarray([0.26862954, 0.26130258, 0.27577711], dtype=np.float32)
    normalized = (pixels - mean) / std
    return np.transpose(normalized, (2, 0, 1))[None, ...]


def _run_model(image: np.ndarray) -> dict[str, object]:
    session, labels = _load_model()
    outputs = session.run(None, {session.get_inputs()[0].name: image})
    scores = np.asarray(outputs[0], dtype=np.float32).reshape(-1)
    if scores.size != len(labels):
        raise RuntimeError(
            f"Model returned {scores.size} scores for {len(labels)} labels."
        )
    if not np.isfinite(scores).all() or np.any(scores < 0) or np.any(scores > 1):
        raise RuntimeError("Model returned invalid probability values.")
    if not np.isclose(float(scores.sum()), 1.0, atol=0.02):
        raise RuntimeError("Model probability scores did not sum to one.")
    return {
        "model": "BioCLIP2",
        "model_id": "bioclip2_snake_classifier",
        "class_mapping_status": "provided_order_matches_metrics_classes",
        "probabilities": scores.tolist(),
    }


def identify_photo(photo: bytes) -> dict[str, object]:
    return _run_model(_prepare_image(photo))


def identify_tensor(tensor_bytes: bytes) -> dict[str, object]:
    expected_values = 224 * 224 * 3
    if len(tensor_bytes) != expected_values * 4:
        raise InvalidPhotoError("The photo tensor has an unexpected size.")
    pixels = np.frombuffer(tensor_bytes, dtype="<f4").reshape(224, 224, 3)
    if not np.isfinite(pixels).all() or np.any(pixels < 0) or np.any(pixels > 255):
        raise InvalidPhotoError("The photo tensor contains invalid pixels.")
    return _run_model(_normalize_hwc(pixels / 255.0))
