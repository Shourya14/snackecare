"""Build state/district occurrence summaries from GBIF with configurable regions."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import httpx

GBIF = "https://api.gbif.org/v1/occurrence/search"


def fetch_occurrences(scientific_name: str, district: str, state: str, *, client: httpx.Client) -> list[dict[str, object]]:
    records: list[dict[str, object]] = []
    offset = 0
    while True:
        response = client.get(GBIF, params={"scientificName": scientific_name, "country": "IN", "stateProvince": state, "county": district, "limit": 300, "offset": offset})
        response.raise_for_status()
        page = response.json()
        results = page.get("results", [])
        records.extend(results)
        if page.get("endOfRecords", True) or not results:
            return records
        offset += len(results)


def summarize(records: list[dict[str, object]]) -> dict[str, object]:
    dated = [int(str(r["year"])) for r in records if r.get("year")]
    return {"occurrence_count": len(records), "last_observed_year": max(dated) if dated else None, "status": "recorded" if records else "possible"}


def build(config_path: Path, output_dir: Path) -> None:
    config = json.loads(config_path.read_text(encoding="utf-8"))
    species = config["species"]
    significance_path = Path(__file__).parents[1] / "data" / "medical_significance.reviewed.json"
    significance_data = json.loads(significance_path.read_text(encoding="utf-8"))
    if species and (
        significance_data.get("review_status") != "reviewed"
        or not significance_data.get("reviewed_at")
    ):
        raise ValueError("medical significance file needs reviewer signoff before species packs can be built")
    significance = {item["species_id"]: item["medical_significance"] for item in significance_data["species"]}
    with httpx.Client(timeout=30, headers={"User-Agent": "SnakeCare-region-pack-builder/1.0"}) as client:
        for region in config["regions"]:
            results = []
            for item in species:
                occurrences = fetch_occurrences(item["scientific_name"], region["district"], region["state"], client=client)
                results.append({**item, "medical_significance": significance.get(item["species_id"], "not_reviewed"), "region_level": "district", "region_code": region["code"], **summarize(occurrences), "source": "GBIF occurrence API"})
            pack = {"schema_version": 1, "region": region, "species": results, "look_alike_groups": config.get("look_alike_groups", []), "decision_questions": config["decision_questions"], "sources": ["GBIF occurrence API"]}
            (output_dir / f"{region['code']}.json").write_text(json.dumps(pack, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=Path("regions"))
    arguments = parser.parse_args()
    arguments.output.mkdir(parents=True, exist_ok=True)
    build(arguments.config, arguments.output)
