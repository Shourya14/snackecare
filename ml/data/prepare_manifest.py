"""Remove tiny, blurry, dark, and perceptual duplicate images; split by observer."""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

import imagehash
import pandas as pd
from PIL import Image, ImageFilter, ImageStat


def _split(group_id: str) -> str:
    bucket = int(hashlib.sha256(group_id.encode("utf-8")).hexdigest()[:8], 16) % 100
    return "train" if bucket < 80 else "validation" if bucket < 90 else "test"


def prepare(manifest_path: Path, output_path: Path, *, minimum_side: int = 128, minimum_brightness: float = 18.0, minimum_edge_variance: float = 1.5) -> pd.DataFrame:
    manifest = pd.read_csv(manifest_path).fillna("")
    required = {"image_path", "species", "observation_id", "observer_id", "license", "author", "source_url"}
    if not required.issubset(manifest.columns):
        raise ValueError(f"manifest missing columns: {sorted(required - set(manifest.columns))}")
    accepted: list[dict[str, object]] = []
    seen_hashes: set[str] = set()
    for row in manifest.to_dict(orient="records"):
        if str(row["license"]).lower() not in {"cc0", "cc-by", "cc-by-sa", "cc-by-nc"}:
            continue
        image_path = Path(str(row["image_path"]))
        if not image_path.is_file():
            continue
        try:
            image = Image.open(image_path).convert("RGB")
        except (OSError, ValueError):
            continue
        if min(image.size) < minimum_side or ImageStat.Stat(image.convert("L")).mean[0] < minimum_brightness:
            continue
        edge_variance = ImageStat.Stat(image.convert("L").filter(ImageFilter.FIND_EDGES)).var[0]
        if edge_variance < minimum_edge_variance:
            continue
        digest = str(imagehash.phash(image))
        if digest in seen_hashes:
            continue
        seen_hashes.add(digest)
        group = str(row.get("observer_id") or row["observation_id"])
        accepted.append({**row, "phash": digest, "split": _split(group)})
    result = pd.DataFrame(accepted)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    result.to_csv(output_path, index=False)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", type=Path, default=Path("data/raw/manifest.csv"))
    parser.add_argument("--output", type=Path, default=Path("data/processed/manifest.csv"))
    args = parser.parse_args()
    prepare(args.manifest, args.output)
