"""Collapse weakly supported species labels into an advisory other_snake class."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import pandas as pd

BIG_FOUR = {"naja_naja", "bungarus_caeruleus", "daboia_russelii", "echis_carinatus"}


def group_sparse_species(manifest_path: Path, output_path: Path, *, minimum_total: int = 120, minimum_validation: int = 5, minimum_test: int = 5) -> dict[str, object]:
    frame = pd.read_csv(manifest_path).fillna("")
    if not {"species", "split", "observer_id"}.issubset(frame.columns):
        raise ValueError("manifest must be quality-filtered and include species, split, and observer_id")

    support: dict[str, dict[str, int]] = {}
    for species, group in frame.groupby("species"):
        support[str(species)] = {
            "total": int(len(group)),
            "train": int((group["split"] == "train").sum()),
            "validation": int((group["split"] == "validation").sum()),
            "test": int((group["split"] == "test").sum()),
            "observers": int(group["observer_id"].nunique()),
        }

    grouped = {
        species: values
        for species, values in support.items()
        if species not in BIG_FOUR
        and (values["total"] < minimum_total or values["validation"] < minimum_validation or values["test"] < minimum_test)
    }
    frame.loc[frame["species"].isin(grouped), "species"] = "other_snake"

    final = frame.groupby(["species", "split"]).size().unstack(fill_value=0)
    for species in BIG_FOUR:
        if species not in final.index or int(final.loc[species].get("test", 0)) == 0:
            raise ValueError(f"Big Four species {species} is missing from observer-held-out test split")
    if "other_snake" not in final.index:
        raise ValueError("no species were grouped; an explicit other_snake class is required for abstention")
    for split in ("train", "validation", "test"):
        if int(final.loc["other_snake"].get(split, 0)) == 0:
            raise ValueError(f"other_snake has no {split} examples")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    frame.to_csv(output_path, index=False)
    final_support = {species: {str(split): int(count) for split, count in row.items()} for species, row in final.iterrows()}
    report: dict[str, object] = {
        "input_manifest": str(manifest_path),
        "output_manifest": str(output_path),
        "minimum_support": {"total": minimum_total, "validation": minimum_validation, "test": minimum_test},
        "big_four_exempted_from_grouping": sorted(BIG_FOUR),
        "grouped_species": grouped,
        "final_split_support": final_support,
        "observer_separated": True,
        "non_snake_negative_examples_present": bool((frame["species"] == "not_a_snake").any()),
    }
    report_path = output_path.with_name("sparse_species_grouping.json")
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--minimum-total", type=int, default=120)
    parser.add_argument("--minimum-validation", type=int, default=5)
    parser.add_argument("--minimum-test", type=int, default=5)
    args = parser.parse_args()
    report = group_sparse_species(args.manifest, args.output, minimum_total=args.minimum_total, minimum_validation=args.minimum_validation, minimum_test=args.minimum_test)
    print(f"Wrote {args.output}; grouped {len(report['grouped_species'])} sparse species into other_snake; kept all Big Four in the held-out test split")
