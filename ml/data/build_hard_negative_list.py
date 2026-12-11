"""Check configured Indian look-alikes in GBIF and emit iNaturalist query targets."""
from __future__ import annotations

import argparse
import json
import time
from pathlib import Path

import httpx
import pandas as pd

GBIF = "https://api.gbif.org/v1"


def build(config_path: Path, output_path: Path) -> pd.DataFrame:
    config = json.loads(config_path.read_text(encoding="utf-8"))
    output: list[dict[str, object]] = []
    with httpx.Client(timeout=30, headers={"User-Agent": "SnakeCare-ML-data-pipeline/1.0"}) as client:
        for taxon in config["taxa"]:
            match_response = client.get(f"{GBIF}/species/match", params={"name": taxon["scientific_name"], "kingdom": "Animalia", "rank": "SPECIES"})
            match_response.raise_for_status()
            match = match_response.json()
            if match.get("rank") != "SPECIES" or not match.get("usageKey"):
                continue
            count_response = client.get(f"{GBIF}/occurrence/search", params={"taxonKey": match["usageKey"], "country": "IN", "limit": 0})
            count_response.raise_for_status()
            count = int(count_response.json().get("count", 0))
            if count:
                output.append({**taxon, "scientific_name": match.get("canonicalName", taxon["scientific_name"]), "gbif_key": match["usageKey"], "india_occurrence_count": count, "source": "GBIF occurrence API"})
            time.sleep(0.2)
    result = pd.DataFrame(output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    result.to_csv(output_path, index=False)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, default=Path("data/hard_negative_taxa.example.json"))
    parser.add_argument("--output", type=Path, default=Path("data/processed/hard_negative_taxa.csv"))
    args = parser.parse_args()
    build(args.config, args.output)
