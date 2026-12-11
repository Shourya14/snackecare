"""Build bundled India state and Pune district packs from GBIF facets.

This script uses the already collected, license-filtered local photo manifest
for tiny example thumbnails. It fetches occurrence counts only (no new photos).
"""
from __future__ import annotations

import argparse
import csv
import json
import re
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import date
from pathlib import Path
from typing import Any

import httpx
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
TARGETS = ROOT / "data/processed/species_india_inaturalist.csv"
METADATA = ROOT / "data/processed/metadata.json"
LABELS = ROOT / "artifacts/india/labels.json"
MANIFEST = ROOT / "data/processed/manifest_india_grouped.csv"
CACHE = ROOT / "data/processed/gbif_state_facets_cache.json"
GBIF_API = "https://api.gbif.org/v1"
_GBIF_REQUEST_LOCK = threading.Lock()
_GBIF_LAST_REQUEST = 0.0
PHOTO_ROOT = ROOT.parent / "mobile/assets/regions/photos"
MOBILE_REGIONS = ROOT.parent / "mobile/assets/regions"

STATES: list[dict[str, str]] = [
    {"code": "IN-AN", "name": "Andaman and Nicobar Islands", "gbif": "Andaman and Nicobar Islands"},
    {"code": "IN-AP", "name": "Andhra Pradesh", "gbif": "Andhra Pradesh"},
    {"code": "IN-AR", "name": "Arunachal Pradesh", "gbif": "Arunachal Pradesh"},
    {"code": "IN-AS", "name": "Assam", "gbif": "Assam"},
    {"code": "IN-BR", "name": "Bihar", "gbif": "Bihar"},
    {"code": "IN-CH", "name": "Chandigarh", "gbif": "Chandigarh"},
    {"code": "IN-CT", "name": "Chhattisgarh", "gbif": "Chhattisgarh"},
    {"code": "IN-DH", "name": "Dadra and Nagar Haveli and Daman and Diu", "gbif": "Daman and Diu"},
    {"code": "IN-DL", "name": "Delhi", "gbif": "NCT of Delhi"},
    {"code": "IN-GA", "name": "Goa", "gbif": "Goa"},
    {"code": "IN-GJ", "name": "Gujarat", "gbif": "Gujarat"},
    {"code": "IN-HR", "name": "Haryana", "gbif": "Haryana"},
    {"code": "IN-HP", "name": "Himachal Pradesh", "gbif": "Himachal Pradesh"},
    {"code": "IN-JK", "name": "Jammu and Kashmir", "gbif": "Jammu and Kashmir"},
    {"code": "IN-JH", "name": "Jharkhand", "gbif": "Jharkhand"},
    {"code": "IN-KA", "name": "Karnataka", "gbif": "Karnataka"},
    {"code": "IN-KL", "name": "Kerala", "gbif": "Kerala"},
    {"code": "IN-LA", "name": "Ladakh", "gbif": "Ladakh"},
    {"code": "IN-LD", "name": "Lakshadweep", "gbif": "Lakshadweep"},
    {"code": "IN-MP", "name": "Madhya Pradesh", "gbif": "Madhya Pradesh"},
    {"code": "IN-MH", "name": "Maharashtra", "gbif": "Maharashtra"},
    {"code": "IN-MN", "name": "Manipur", "gbif": "Manipur"},
    {"code": "IN-ML", "name": "Meghalaya", "gbif": "Meghalaya"},
    {"code": "IN-MZ", "name": "Mizoram", "gbif": "Mizoram"},
    {"code": "IN-NL", "name": "Nagaland", "gbif": "Nagaland"},
    {"code": "IN-OR", "name": "Odisha", "gbif": "Odisha"},
    {"code": "IN-PY", "name": "Puducherry", "gbif": "Puducherry"},
    {"code": "IN-PB", "name": "Punjab", "gbif": "Punjab"},
    {"code": "IN-RJ", "name": "Rajasthan", "gbif": "Rajasthan"},
    {"code": "IN-SK", "name": "Sikkim", "gbif": "Sikkim"},
    {"code": "IN-TN", "name": "Tamil Nadu", "gbif": "Tamil Nadu"},
    {"code": "IN-TG", "name": "Telangana", "gbif": "Telangana"},
    {"code": "IN-TR", "name": "Tripura", "gbif": "Tripura"},
    {"code": "IN-UP", "name": "Uttar Pradesh", "gbif": "Uttar Pradesh"},
    {"code": "IN-UT", "name": "Uttarakhand", "gbif": "Uttarakhand"},
    {"code": "IN-WB", "name": "West Bengal", "gbif": "West Bengal"},
]

BIG_FOUR = {"naja_naja", "bungarus_caeruleus", "daboia_russelii", "echis_carinatus"}
QUESTIONS = [
    {"id": "pattern", "prompt": "What body pattern did you notice?", "answers": ["bands", "spots", "plain", "unknown"]},
    {"id": "head", "prompt": "How did the head look from a distance?", "answers": ["broad", "narrow", "unknown"]},
    {"id": "size", "prompt": "Approximate length?", "answers": ["under 50 cm", "50–150 cm", "over 150 cm", "unknown"]},
    {"id": "colour", "prompt": "Main colour?", "answers": ["brown", "black", "green", "other", "unknown"]},
    {"id": "place", "prompt": "Where was it seen?", "answers": ["indoors", "garden", "farm", "woodland", "unknown"]},
    {"id": "time", "prompt": "When was it seen?", "answers": ["day", "night", "unknown"]},
]


def norm(value: str) -> str:
    return re.sub(r"[^a-z]", "", value.casefold())


def load_inputs() -> tuple[list[dict[str, str]], dict[str, Any], dict[str, Any], dict[str, dict[str, str]]]:
    with TARGETS.open(encoding="utf-8", newline="") as stream:
        target_rows = list(csv.DictReader(stream))
    metadata = json.loads(METADATA.read_text(encoding="utf-8"))
    labels = json.loads(LABELS.read_text(encoding="utf-8"))
    photo_rows: dict[str, dict[str, str]] = {}
    with MANIFEST.open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream):
            species_id = row.get("taxon_species_id", "")
            if species_id in photo_rows or row.get("split") != "train":
                continue
            if row.get("license", "").casefold() not in {"cc0", "cc-by", "cc-by-sa", "cc-by-nc"}:
                continue
            photo_rows[species_id] = row
    label_by_id = {item["species_id"]: item for item in labels["labels"]}
    species = []
    for row in target_rows:
        species_id = row["species_id"]
        label = label_by_id.get(species_id)
        if label is None or species_id == "other_snake":
            continue
        species.append({
            "species_id": species_id,
            "scientific_name": row["scientific_name"],
            "common_names": label.get("common_names", metadata.get(species_id, {}).get("common_names", {})),
            "medical_significance": label.get("medical_significance", "not_reviewed"),
        })
    return species, metadata, labels, photo_rows


def gbif_get(client: httpx.Client, path: str, params: dict[str, Any]) -> dict[str, Any]:
    global _GBIF_LAST_REQUEST
    for attempt in range(5):
        with _GBIF_REQUEST_LOCK:
            delay = 0.5 - (time.monotonic() - _GBIF_LAST_REQUEST)
            if delay > 0:
                time.sleep(delay)
            response = client.get(f"{GBIF_API}/{path}", params=params)
            _GBIF_LAST_REQUEST = time.monotonic()
        if response.status_code == 429:
            retry_after = response.headers.get("Retry-After")
            time.sleep(float(retry_after) if retry_after and retry_after.isdigit() else min(30, 2 ** (attempt + 2)))
            continue
        response.raise_for_status()
        return response.json()
    raise RuntimeError(f"GBIF kept rate-limiting {path}; retry the cached build later")


def fetch_taxon_facets(item: dict[str, str]) -> tuple[str, dict[str, int], int]:
    headers = {"User-Agent": "SnakeCare-offline-region-pack-builder/1.0 (non-commercial demo)"}
    with httpx.Client(timeout=25, headers=headers) as client:
        match = gbif_get(client, "species/match", {"name": item["scientific_name"], "rank": "SPECIES", "strict": "true"})
        key = match.get("usageKey")
        if key is None:
            return item["species_id"], {}, 0
        payload = gbif_get(client, "occurrence/search", {
            "taxonKey": key, "country": "IN", "facet": "stateProvince", "facetLimit": 100, "limit": 0,
        })
        counts: dict[str, int] = {}
        for facet in payload.get("facets", []):
            if facet.get("field") == "STATE_PROVINCE":
                counts = {str(value["name"]): int(value["count"]) for value in facet.get("counts", [])}
        return item["species_id"], counts, int(payload.get("count", 0))


def fetch_pune_count(item: dict[str, str]) -> tuple[str, int, int | None]:
    headers = {"User-Agent": "SnakeCare-offline-region-pack-builder/1.0 (non-commercial demo)"}
    with httpx.Client(timeout=25, headers=headers) as client:
        match = gbif_get(client, "species/match", {"name": item["scientific_name"], "rank": "SPECIES", "strict": "true"})
        key = match.get("usageKey")
        if key is None:
            return item["species_id"], 0, None
        payload = gbif_get(client, "occurrence/search", {
            "taxonKey": key,
            "country": "IN",
            "gadm.level2.gid": "IND.20.26_1",
            "facet": "year",
            "facetLimit": 300,
            "limit": 0,
        })
    years = [
        int(value["name"])
        for facet in payload.get("facets", [])
        if facet.get("field") == "YEAR"
        for value in facet.get("counts", [])
        if str(value.get("name", "")).isdigit()
    ]
    return item["species_id"], int(payload.get("count", 0)), max(years) if years else None


def render_thumbnail(species_id: str, row: dict[str, str]) -> dict[str, str] | None:
    source = ROOT / row["image_path"]
    if not source.is_file():
        return None
    PHOTO_ROOT.mkdir(parents=True, exist_ok=True)
    target = PHOTO_ROOT / f"{species_id}.jpg"
    if not target.exists():
        with Image.open(source) as image:
            image = ImageOps.exif_transpose(image).convert("RGB")
            image.thumbnail((360, 260))
            image.save(target, format="JPEG", quality=72, optimize=True)
    license_name = row["license"].upper().replace("-", "-")
    license_url = {
        "CC0": "https://creativecommons.org/publicdomain/zero/1.0/",
        "CC-BY": "https://creativecommons.org/licenses/by/4.0/",
        "CC-BY-SA": "https://creativecommons.org/licenses/by-sa/4.0/",
        "CC-BY-NC": "https://creativecommons.org/licenses/by-nc/4.0/",
    }.get(license_name, "")
    author = row.get("author", "Unknown author")
    return {
        "asset": f"assets/regions/photos/{species_id}.jpg",
        "license": license_name,
        "license_url": license_url,
        "author": author,
        "source_url": row.get("source_url", ""),
        "attribution": f"Photo: {author} · {license_name} · {row.get('source_url', '')}",
    }


def build(output_dir: Path) -> None:
    species, _metadata, _labels, photo_rows = load_inputs()
    cache = json.loads(CACHE.read_text(encoding="utf-8")) if CACHE.exists() else {}
    pending_facets = [item for item in species if not isinstance(cache.get(item["species_id"]), dict)]
    with ThreadPoolExecutor(max_workers=5) as pool:
        futures = {pool.submit(fetch_taxon_facets, item): item for item in pending_facets}
        for future in as_completed(futures):
            species_id, state_counts, india_count = future.result()
            cache[species_id] = {
                "states": state_counts,
                "india_count": india_count,
            }
            CACHE.write_text(json.dumps(cache, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(f"GBIF state facets {species_id}: {india_count} India records")
    pending_pune = [item for item in species if "pune_count" not in cache.get(item["species_id"], {})]
    with ThreadPoolExecutor(max_workers=5) as pool:
        futures = {pool.submit(fetch_pune_count, item): item for item in pending_pune}
        for future in as_completed(futures):
            species_id, pune_count, last_year = future.result()
            cache.setdefault(species_id, {}).update({"pune_count": pune_count, "pune_last_observed_year": last_year})
            CACHE.write_text(json.dumps(cache, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(f"GBIF Pune {species_id}: {pune_count} district records")
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    CACHE.write_text(json.dumps(cache, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    output_dir.mkdir(parents=True, exist_ok=True)
    MOBILE_REGIONS.mkdir(parents=True, exist_ok=True)
    pack_specs = [(region, "state", None) for region in STATES]
    pune = {"code": "IN-MH-PUNE", "name": "Pune district", "state_code": "IN-MH", "gbif": "Maharashtra"}
    pack_specs.append((pune, "district", "Pune"))
    index: list[dict[str, str]] = []
    for region, level, district in pack_specs:
        records = []
        for item in species:
            cached_species = cache.get(item["species_id"], {})
            facet_counts = cached_species.get("states", {})
            state_count = next((int(v) for k, v in facet_counts.items() if norm(k) == norm(region["gbif"])), 0)
            count = state_count if not district else int(cached_species.get("pune_count", 0))
            is_big_four = item["species_id"] in BIG_FOUR
            if (state_count if district else count) <= 0 and not is_big_four:
                continue
            photo = render_thumbnail(item["species_id"], photo_rows[item["species_id"]]) if item["species_id"] in photo_rows else None
            records.append({
                **item,
                "region_level": level,
                "region_code": region["code"],
                "status": "recorded" if count > 0 else "possible",
                "occurrence_count": count,
                "last_observed_year": cached_species.get("pune_last_observed_year") if district else None,
                "source": "GBIF occurrence search API; counts are records, not abundance" if not district else "GBIF occurrence search API filtered to GADM Maharashtra district Pune (IND.20.26_1)",
                "visual_features": ["Visual details have not been locally reviewed.", "Do not approach or handle the snake."],
                "size": "Not reviewed for this offline pack",
                "habitat": "Not reviewed for this offline pack",
                "active_time": "Not reviewed for this offline pack",
                "photo": photo or {"asset": None, "license": "", "author": "", "source_url": ""},
                "attribution": photo["attribution"] if photo else "No locally bundled licensed photo is available for this species.",
                "decision_tags": {},
            })
        code = region["code"]
        state_name = region["name"] if level == "state" else "Maharashtra"
        pack = {
            "schema_version": 1,
            "region": {"code": code, "name": region["name"], "state_code": region.get("state_code", code), "district_code": code if level == "district" else None},
            "species": records,
            "look_alike_groups": [],
            "decision_questions": QUESTIONS,
            "sources": ["GBIF occurrence search API; fetched " + date.today().isoformat(), "iNaturalist Research Grade exemplar photos from the existing license-filtered dataset; CC BY-NC use is non-commercial-demo-only"],
            "data_note": "Occurrence data are incomplete and observer-biased; no record does not establish absence. Species details and look-alike notes are awaiting local expert review.",
        }
        target = output_dir / f"{code}.json"
        target.write_text(json.dumps(pack, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        if output_dir.resolve() != MOBILE_REGIONS.resolve():
            (MOBILE_REGIONS / target.name).write_text(target.read_text(encoding="utf-8"), encoding="utf-8")
        index.append({"code": code, "name": region["name"], "state": state_name, "district": district or "", "level": level})
        print(f"Wrote {code}: {len(records)} candidates")
    index.sort(key=lambda item: (item["state"], item["level"] != "district", item["name"]))
    (MOBILE_REGIONS / "index.json").write_text(json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (output_dir / "index.json").write_text(json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "regions")
    build(parser.parse_args().output)
