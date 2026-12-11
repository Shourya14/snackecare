"""Compare center-crop and three-view inference on held-out image splits.

Run from ``ml`` after exporting the ONNX model. This is an evaluation tool;
it does not modify the installed model or its labels.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import onnxruntime as ort
import pandas as pd
from PIL import Image, ImageOps
from sklearn.metrics import accuracy_score, top_k_accuracy_score

BIG_FOUR = {
    "naja_naja",
    "bungarus_caeruleus",
    "daboia_russelii",
    "echis_carinatus",
}
SIZE = 224


def views(image: Image.Image) -> list[np.ndarray]:
    image = ImageOps.exif_transpose(image).convert("RGB")
    width, height = image.size
    side = min(width, height)
    max_x, max_y = width - side, height - side
    center_x, center_y = max_x // 2, max_y // 2
    positions = [(center_x, center_y)]
    if width > height:
        positions.extend([(0, center_y), (max_x, center_y)])
    elif height > width:
        positions.extend([(center_x, 0), (center_x, max_y)])
    return [
        np.asarray(
            image.crop((x, y, x + side, y + side)).resize((SIZE, SIZE)),
            dtype=np.float32,
        )
        for x, y in positions
    ]


def metrics(rows: pd.DataFrame, label_index: dict[str, int], logits: np.ndarray) -> dict[str, object]:
    target = rows["species"].map(label_index).to_numpy(dtype=np.int64)
    pred = logits.argmax(axis=1)
    big_four = {}
    for species in sorted(BIG_FOUR):
        mask = rows["species"].to_numpy() == species
        big_four[species] = {
            "recall_top1": float((pred[mask] == label_index[species]).mean()) if mask.any() else None,
            "recall_top3": float(np.mean([
                label_index[species] in np.argpartition(logits[i], -3)[-3:]
                for i in np.flatnonzero(mask)
            ])) if mask.any() else None,
            "support": int(mask.sum()),
        }
    return {
        "sample_count": int(len(rows)),
        "top1_accuracy": float(accuracy_score(target, pred)),
        "top3_accuracy": float(top_k_accuracy_score(
            target, logits, k=min(3, len(label_index)),
            labels=np.arange(len(label_index)),
        )),
        "big_four": big_four,
    }


def evaluate(manifest_path: Path, model_path: Path, labels_path: Path) -> dict[str, object]:
    rows = pd.read_csv(manifest_path).fillna("")
    label_data = json.loads(labels_path.read_text(encoding="utf-8"))
    labels = label_data["labels"]
    label_index = {item["species_id"]: int(item["index"]) for item in labels}
    session = ort.InferenceSession(str(model_path), providers=["CPUExecutionProvider"])
    input_name = session.get_inputs()[0].name
    output: dict[str, object] = {
        "note": "Three-position crop mean-logit experiment; not installed in the app.",
        "model_version": label_data["model_version"],
        "splits": {},
    }
    for split in ("validation", "test"):
        split_rows = rows.loc[rows["split"] == split].reset_index(drop=True)
        center_logits: list[np.ndarray] = []
        multiview_logits: list[np.ndarray] = []
        for relative_path in split_rows["image_path"].astype(str):
            with Image.open(relative_path) as image:
                tiles = views(image)
            tile_logits = [
                session.run(None, {input_name: tile[None, ...]})[0][0]
                for tile in tiles
            ]
            center_logits.append(tile_logits[0])
            multiview_logits.append(np.mean(tile_logits, axis=0))
        baseline = np.stack(center_logits)
        multiview = np.stack(multiview_logits)
        output["splits"][split] = {
            "center_crop": metrics(split_rows, label_index, baseline),
            "three_view_mean_logits": metrics(split_rows, label_index, multiview),
        }
        print(split, json.dumps(output["splits"][split], sort_keys=True))
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", type=Path, default=Path("data/processed/manifest_india_grouped.csv"))
    parser.add_argument("--model", type=Path, default=Path("artifacts/india/species_model.onnx"))
    parser.add_argument("--labels", type=Path, default=Path("artifacts/india/labels.json"))
    parser.add_argument("--output", type=Path, default=Path("artifacts/india/multicrop_metrics.json"))
    args = parser.parse_args()
    result = evaluate(args.manifest, args.model, args.labels)
    args.output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
