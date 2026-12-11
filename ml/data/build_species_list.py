"""Join an authorized Reptile Database checklist with GBIF India occurrences."""
from __future__ import annotations

import argparse
import json
import re
import time
from pathlib import Path

import httpx
import pandas as pd

GBIF = "https://api.gbif.org/v1"


def _column(frame: pd.DataFrame, candidates: tuple[str, ...]) -> str:
    normalized = {str(name).strip().lower(): str(name) for name in frame.columns}
    for candidate in candidates:
        if candidate in normalized:
            return normalized[candidate]
    raise ValueError(f"Checklist is missing one of these columns: {candidates}")


def _optional_column(frame: pd.DataFrame, candidates: tuple[str, ...]) -> str | None:
    normalized = {str(name).strip().lower(): str(name) for name in frame.columns}
    return next((normalized[candidate] for candidate in candidates if candidate in normalized), None)


def _slug(scientific_name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", scientific_name.lower()).strip("_")


def gbif_match(client: httpx.Client, name: str) -> dict[str, object] | None:
    response = client.get(f"{GBIF}/species/match", params={"name": name, "kingdom": "Animalia", "rank": "SPECIES"})
    response.raise_for_status()
    match = response.json()
    if match.get("rank") != "SPECIES" or match.get("matchType") == "NONE" or not match.get("usageKey"):
        return None
    return match


def occurrence_count(client: httpx.Client, taxon_key: int, **filters: str) -> int:
    response = client.get(
        f"{GBIF}/occurrence/search",
        params={"taxonKey": taxon_key, "country": "IN", "limit": 0, **filters},
    )
    response.raise_for_status()
    return int(response.json().get("count", 0))


def build(input_csv: Path, output_csv: Path) -> None:
    reader = pd.read_excel if input_csv.suffix.lower() in {".xls", ".xlsx"} else pd.read_csv
    frame = reader(input_csv, dtype=str).fillna("")
    name_column = _optional_column(frame, ("scientific name", "scientific_name", "species - author - year combination"))
    genus_column = _optional_column(frame, ("genus",))
    epithet_column = _optional_column(frame, ("species", "specific epithet"))
    if name_column is None and (genus_column is None or epithet_column is None):
        raise ValueError("Checklist needs a scientific-name field or genus and species columns")
    higher_column = _column(frame, ("higher taxa", "order", "taxon higher"))
    distribution_column = _column(frame, ("distribution", "country distribution", "countries"))
    common_column = _optional_column(frame, ("common names", "common_name", "common names*"))
    records: list[dict[str, object]] = []
    with httpx.Client(timeout=30, headers={"User-Agent": "SnakeCare-ML-data-pipeline/1.0"}) as client:
        for _, row in frame.iterrows():
            higher_taxa = str(row[higher_column]).lower()
            if "serpentes" not in higher_taxa and "snake" not in higher_taxa:
                continue
            distribution = str(row[distribution_column]).lower()
            if "india" not in distribution:
                continue
            name = str(row[name_column]).strip() if name_column else f"{row[genus_column]} {row[epithet_column]}".strip()
            if not name or len(name.split()) < 2:
                continue
            match = gbif_match(client, name)
            if match is None:
                continue
            key = int(match["usageKey"])
            india_count = occurrence_count(client, key)
            if india_count == 0:
                continue
            mh_count = occurrence_count(client, key, stateProvince="Maharashtra")
            pune_count = occurrence_count(client, key, stateProvince="Maharashtra", county="Pune")
            records.append(
                {
                    "species_id": _slug(str(match.get("canonicalName", name))),
                    "scientific_name": str(match.get("canonicalName", name)),
                    "gbif_key": key,
                    "india_occurrence_count": india_count,
                    "maharashtra_occurrence_count": mh_count,
                    "pune_occurrence_count": pune_count,
                    "reptile_database_name": name,
                    "common_names": json.dumps({"en": str(row[common_column]).strip()} if common_column and str(row[common_column]).strip() else {}),
                    "label": _slug(str(match.get("canonicalName", name))),
                    "source": "The Reptile Database; GBIF occurrence API",
                }
            )
            time.sleep(0.2)
    output_csv.parent.mkdir(parents=True, exist_ok=True)
    result = pd.DataFrame(records).drop_duplicates("species_id")
    result.to_csv(output_csv, index=False)
    significance_path = Path(__file__).parents[1] / "data" / "medical_significance.reviewed.json"
    reviewed = json.loads(significance_path.read_text(encoding="utf-8"))
    significance = {
        item["species_id"]: item
        for item in reviewed.get("species", [])
    } if reviewed.get("review_status") == "reviewed" and reviewed.get("reviewed_at") else {}
    metadata = {
        row["species_id"]: {
            "common_names": json.loads(row["common_names"]),
            **{key: value for key, value in significance.get(row["species_id"], {}).items() if key != "species_id"},
        }
        for row in result.to_dict(orient="records")
    }
    (output_csv.parent / "metadata.json").write_text(json.dumps(metadata, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reptile-checklist", type=Path, required=True, help="Authorized CSV export from The Reptile Database")
    parser.add_argument("--output", type=Path, default=Path("data/processed/species_india.csv"))
    args = parser.parse_args()
    build(args.reptile_checklist, args.output)
