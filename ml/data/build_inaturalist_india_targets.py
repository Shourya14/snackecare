"""Build a reproducible India-only species target list from iNaturalist counts."""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

import httpx
import pandas as pd

API = "https://api.inaturalist.org/v1"
INDIA_PLACE_ID = 6681
SERPENTES_TAXON_ID = 85553
PHOTO_LICENSES = "cc0,cc-by,cc-by-sa,cc-by-nc"
BIG_FOUR = {
    "naja_naja",
    "bungarus_caeruleus",
    "daboia_russelii",
    "echis_carinatus",
}


def slug(value: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", value.casefold()).strip("_")


def build(output: Path, minimum_observations: int = 40) -> pd.DataFrame:
    headers = {"User-Agent": "SnakeCare-ML-data-pipeline/1.0 (India research-grade image curation)"}
    with httpx.Client(timeout=45, headers=headers) as client:
        def species_counts(taxon_id: int) -> list[dict[str, object]]:
            response = client.get(
                f"{API}/observations/species_counts",
                params={
                    "taxon_id": taxon_id,
                    "place_id": INDIA_PLACE_ID,
                    "quality_grade": "research",
                    "photos": "true",
                    "photo_license": PHOTO_LICENSES,
                    "per_page": 500,
                },
            )
            response.raise_for_status()
            return response.json().get("results", [])

        snake_counts = species_counts(SERPENTES_TAXON_ID)
        reptile_counts = species_counts(26036)

    rows: list[dict[str, object]] = []
    other_snake_rows: list[dict[str, object]] = []
    metadata: dict[str, dict[str, object]] = {}
    for entry in snake_counts:
        taxon = entry.get("taxon") or {}
        if taxon.get("rank") != "species":
            continue
        name = str(taxon.get("name") or "").strip()
        count = int(entry.get("count") or 0)
        species_id = slug(name)
        if len(name.split()) < 2:
            continue
        common_name = str(taxon.get("preferred_common_name") or "").strip()
        record = {
            "species_id": species_id,
            "scientific_name": name,
            "label": species_id if count >= minimum_observations or species_id in BIG_FOUR else "other_snake",
            "taxon_id": int(taxon["id"]),
            "india_research_grade_observations": count,
            "source": "iNaturalist Research Grade; India place 6681; CC0/CC-BY/CC-BY-SA/CC-BY-NC photos (non-commercial demo)",
        }
        if count >= minimum_observations or species_id in BIG_FOUR:
            rows.append(record)
            metadata[species_id] = {
                "common_names": {"en": common_name} if common_name else {},
                "source": "iNaturalist taxon metadata; common name requires editorial review",
            }
        else:
            other_snake_rows.append(record)

    # Add a broad, bounded set of image-bearing Indian reptiles outside Serpentes
    # as a shared abstention class. Keep one leading species per genus so this is
    # not just a lizard-only negative class.
    negative_rows: list[dict[str, object]] = []
    seen_genera: set[str] = set()
    for entry in reptile_counts:
        taxon = entry.get("taxon") or {}
        ancestors = taxon.get("ancestor_ids") or []
        if taxon.get("rank") != "species" or SERPENTES_TAXON_ID in ancestors:
            continue
        count = int(entry.get("count") or 0)
        if count < 20:
            continue
        name = str(taxon.get("name") or "").strip()
        parts = name.split()
        if len(parts) < 2 or parts[0].casefold() in seen_genera:
            continue
        seen_genera.add(parts[0].casefold())
        negative_rows.append(
            {
                "species_id": slug(name),
                "scientific_name": name,
                "label": "not_a_snake",
                "taxon_id": int(taxon["id"]),
                "india_research_grade_observations": count,
                "source": "iNaturalist Research Grade; India place 6681; CC0/CC-BY/CC-BY-SA/CC-BY-NC photos (non-commercial demo)",
            }
        )
        if len(negative_rows) >= 20:
            break

    frame = pd.DataFrame(rows).sort_values(
        ["india_research_grade_observations", "species_id"], ascending=[False, True]
    )
    missing_big_four = BIG_FOUR - set(frame["species_id"])
    if missing_big_four:
        raise ValueError(f"iNaturalist India inventory is missing Big Four taxa: {sorted(missing_big_four)}")
    if frame.empty:
        raise ValueError("The iNaturalist India query returned no eligible species")

    output.parent.mkdir(parents=True, exist_ok=True)
    frame.to_csv(output, index=False)
    pd.DataFrame(other_snake_rows).to_csv(output.parent / "other_snake_targets.csv", index=False)
    pd.DataFrame(negative_rows).to_csv(output.parent / "inat_negative_targets.csv", index=False)
    pd.concat(
        [frame, pd.DataFrame(other_snake_rows), pd.DataFrame(negative_rows)],
        ignore_index=True,
    ).to_csv(output.parent / "download_targets_india.csv", index=False)
    metadata["other_snake"] = {
        "common_names": {"en": "Other snake species"},
        "medical_significance": "not_reviewed",
        "source": "Grouped low-frequency India snake taxa; not a confirmed species identification",
    }
    (output.parent / "metadata.json").write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    summary = {
        "source": "iNaturalist API /observations/species_counts",
        "india_place_id": INDIA_PLACE_ID,
        "serpentes_taxon_id": SERPENTES_TAXON_ID,
        "quality_grade": "research",
        "photo_licenses": ["cc0", "cc-by", "cc-by-sa", "cc-by-nc"],
        "minimum_observations_per_species": minimum_observations,
        "eligible_species": int(len(frame)),
        "eligible_snake_observations_in_inventory": int(
            sum(int(item.get("count") or 0) for item in snake_counts)
        ),
        "grouped_rare_snake_taxa": len(other_snake_rows),
        "negative_reptile_taxa": len(negative_rows),
        "observation_counts_are_not_image_counts": True,
        "exact_coordinates_collected": False,
    }
    (output.parent / "inat_india_inventory.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return frame


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=Path("data/processed/species_india_inaturalist.csv"))
    parser.add_argument("--minimum-observations", type=int, default=40)
    args = parser.parse_args()
    result = build(args.output, args.minimum_observations)
    print(
        f"Wrote {len(result)} India snake species plus rare-snake and non-snake target lists; "
        f"minimum observed count={args.minimum_observations}; target={args.output}"
    )
