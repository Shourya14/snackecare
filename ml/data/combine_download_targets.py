"""Append reviewed non-snake taxa as the shared not_a_snake training label."""
from __future__ import annotations

import argparse
from pathlib import Path

import pandas as pd


def combine(snakes_csv: Path, negatives_csv: Path, output_csv: Path) -> None:
    snakes = pd.read_csv(snakes_csv).fillna("")
    negatives = pd.read_csv(negatives_csv).fillna("")
    required = {"species_id", "scientific_name", "label"}
    if not required.issubset(negatives.columns):
        raise ValueError(f"negative taxa missing columns: {sorted(required - set(negatives.columns))}")
    negatives = negatives[negatives["label"] == "not_a_snake"]
    if negatives["scientific_name"].astype(str).str.contains("REPLACE_WITH").any():
        raise ValueError("replace all placeholder negative taxa with reviewed accepted scientific names")
    combined = pd.concat([snakes, negatives], ignore_index=True, sort=False)
    combined = combined.drop_duplicates(["species_id", "scientific_name"])
    output_csv.parent.mkdir(parents=True, exist_ok=True)
    combined.to_csv(output_csv, index=False)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--snakes", type=Path, default=Path("data/processed/species_india.csv"))
    parser.add_argument("--negatives", type=Path, default=Path("data/hard_negative_taxa.csv"))
    parser.add_argument("--output", type=Path, default=Path("data/processed/download_targets.csv"))
    args = parser.parse_args()
    combine(args.snakes, args.negatives, args.output)
