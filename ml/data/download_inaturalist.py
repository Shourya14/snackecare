"""Resumable iNaturalist research-grade image download with per-photo license checks."""
from __future__ import annotations

import argparse
import csv
import time
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

import httpx
import pandas as pd

API = "https://api.inaturalist.org/v1"
ALLOWED_LICENSES = {"cc0", "cc-by", "cc-by-sa", "cc-by-nc"}
HEADERS = {"User-Agent": "SnakeCare-ML-data-pipeline/1.0 (research-grade licensed image acquisition)"}
_last_request = 0.0


def _get(client: httpx.Client, url: str, **kwargs: Any) -> httpx.Response:
    global _last_request
    host = urlparse(url).netloc.casefold()
    minimum_interval = 1.1 if host == "api.inaturalist.org" else 0.2
    for attempt in range(5):
        delay = minimum_interval - (time.monotonic() - _last_request)
        if delay > 0:
            time.sleep(delay)
        try:
            response = client.get(url, **kwargs)
            _last_request = time.monotonic()
        except httpx.TransportError:
            if attempt == 4:
                raise
            time.sleep(min(2**attempt, 15))
            continue
        if response.status_code not in {429, 500, 502, 503, 504}:
            return response
        if attempt == 4:
            return response
        retry_after = response.headers.get("Retry-After", "")
        try:
            wait = float(retry_after)
        except ValueError:
            wait = float(min(2**attempt, 15))
        time.sleep(max(wait, minimum_interval))
    raise RuntimeError("iNaturalist request retry loop ended unexpectedly")


def exact_taxon_id(client: httpx.Client, name: str) -> int | None:
    response = _get(client, f"{API}/taxa/autocomplete", params={"q": name, "rank": "species", "per_page": 10})
    response.raise_for_status()
    payload = response.json()
    taxa = payload.get("results", []) if isinstance(payload, dict) else payload
    for taxon in taxa:
        if taxon.get("name", "").casefold() == name.casefold() and taxon.get("rank") == "species":
            return int(taxon["id"])
    return None


def _image_url(url: str) -> str:
    return url.replace("square.", "medium.").replace("small.", "medium.")


def eligible_photo(photo: dict[str, object]) -> bool:
    return str(photo.get("license_code") or "").lower() in ALLOWED_LICENSES


def download(
    species_csv: Path,
    output_dir: Path,
    max_per_species: int,
    place_id: int | None = None,
    other_snake_max_per_species: int = 10,
    not_a_snake_max_per_species: int = 20,
) -> None:
    manifest_path = output_dir / "manifest.csv"
    output_dir.mkdir(parents=True, exist_ok=True)
    existing: set[tuple[str, str]] = set()
    existing_counts: dict[str, int] = {}
    if manifest_path.exists():
        with manifest_path.open(encoding="utf-8", newline="") as stream:
            rows = list(csv.DictReader(stream))
            existing = {(row["observation_id"], row["photo_id"]) for row in rows}
            for row in rows:
                key = row.get("taxon_species_id") or row["species"]
                existing_counts[key] = existing_counts.get(key, 0) + 1
    fields = ["image_path", "species", "taxon_species_id", "scientific_name", "license", "author", "source_url", "observation_id", "photo_id", "observer_id", "observer_login"]
    write_header = not manifest_path.exists()
    with manifest_path.open("a", encoding="utf-8", newline="") as manifest, httpx.Client(timeout=40, headers=HEADERS, follow_redirects=True) as client:
        writer = csv.DictWriter(manifest, fieldnames=fields)
        if write_header:
            writer.writeheader()
        for row in pd.read_csv(species_csv).to_dict(orient="records"):
            species_id = str(row["species_id"])
            label = str(row.get("label") or species_id)
            name = str(row["scientific_name"])
            species_cap = (
                other_snake_max_per_species
                if label == "other_snake"
                else not_a_snake_max_per_species
                if label == "not_a_snake"
                else max_per_species
            )
            configured_taxon_id = row.get("taxon_id")
            taxon_id = (
                int(configured_taxon_id)
                if pd.notna(configured_taxon_id) and str(configured_taxon_id).strip()
                else exact_taxon_id(client, name)
            )
            if taxon_id is None:
                print(f"skip (taxon not found): {name}", flush=True)
                continue
            written = existing_counts.get(species_id, 0)
            page = 1
            while written < species_cap:
                response = _get(
                    client,
                    f"{API}/observations",
                    params={"taxon_id": taxon_id, "place_id": place_id, "quality_grade": "research", "photos": "true", "photo_license": ",".join(sorted(ALLOWED_LICENSES)), "per_page": 200, "page": page, "order": "desc", "order_by": "observed_on"},
                )
                response.raise_for_status()
                observations = response.json().get("results", [])
                if not observations:
                    break
                for observation in observations:
                    if observation.get("quality_grade") != "research":
                        continue
                    for photo in observation.get("photos", []):
                        license_code = str(photo.get("license_code") or "").lower()
                        if not eligible_photo(photo):
                            continue
                        observation_id = str(observation["id"])
                        photo_id = str(photo.get("id", ""))
                        if not photo_id or (observation_id, photo_id) in existing:
                            continue
                        suffix = Path(urlparse(photo.get("url", "")).path).suffix or ".jpg"
                        target = output_dir / "images" / species_id / f"{observation_id}_{photo_id}{suffix}"
                        target.parent.mkdir(parents=True, exist_ok=True)
                        image_response = _get(client, _image_url(photo["url"]))
                        if image_response.is_success and image_response.content:
                            target.write_bytes(image_response.content)
                            user = observation.get("user", {})
                            writer.writerow({"image_path": target.as_posix(), "species": label, "taxon_species_id": species_id, "scientific_name": name, "license": license_code, "author": photo.get("attribution") or user.get("login", ""), "source_url": f"https://www.inaturalist.org/observations/{observation_id}", "observation_id": observation_id, "photo_id": photo_id, "observer_id": user.get("id", ""), "observer_login": user.get("login", "")})
                            manifest.flush()
                            existing.add((observation_id, photo_id))
                            written += 1
                            if written >= species_cap:
                                break
                    if written >= species_cap:
                        break
                if len(observations) < 200:
                    break
                page += 1
                time.sleep(1.1)
            print(f"{label}: downloaded {written} licensed photos", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--species", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=Path("data/raw"))
    parser.add_argument("--max-per-species", type=int, default=500)
    parser.add_argument("--other-snake-max-per-species", type=int, default=10)
    parser.add_argument("--not-a-snake-max-per-species", type=int, default=20)
    parser.add_argument("--place-id", type=int, help="Filter observations to an iNaturalist place, e.g. India 6681")
    args = parser.parse_args()
    download(
        args.species,
        args.output,
        args.max_per_species,
        args.place_id,
        args.other_snake_max_per_species,
        args.not_a_snake_max_per_species,
    )
