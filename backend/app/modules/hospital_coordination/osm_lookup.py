from __future__ import annotations

import asyncio
import time
from typing import Any

import httpx

NOMINATIM_SEARCH_URL = "https://nominatim.openstreetmap.org/search"
_CACHE_TTL_SECONDS = 600
_CACHE_MAX_ITEMS = 128
_request_lock = asyncio.Lock()
_last_request_at = 0.0
_cache: dict[tuple[float, float, float, float], tuple[float, list[dict[str, Any]]]] = {}


class MappedHospitalLookupError(Exception):
    """The external map service could not return a hospital search result."""


async def search_mapped_hospitals(
    *, west: float, south: float, east: float, north: float, limit: int = 50
) -> list[dict[str, Any]]:
    """Search a coarse area in OSM without persisting or logging coordinates."""
    key = (round(west, 2), round(south, 2), round(east, 2), round(north, 2))
    cached = _cache.get(key)
    if cached is not None and cached[0] > time.monotonic():
        return cached[1]

    global _last_request_at
    async with _request_lock:
        cached = _cache.get(key)
        if cached is not None and cached[0] > time.monotonic():
            return cached[1]
        delay = 1.0 - (time.monotonic() - _last_request_at)
        if delay > 0:
            await asyncio.sleep(delay)
        _last_request_at = time.monotonic()
        try:
            async with httpx.AsyncClient(
                timeout=httpx.Timeout(12.0),
                headers={
                    "Accept": "application/json",
                    "User-Agent": "SnakeCare/0.1 (nearby hospital search; non-commercial demo)",
                },
            ) as client:
                response = await client.get(
                    NOMINATIM_SEARCH_URL,
                    params={
                        "q": "hospital",
                        "format": "jsonv2",
                        "limit": min(max(limit, 1), 50),
                        "viewbox": f"{west},{north},{east},{south}",
                        "bounded": 1,
                        "countrycodes": "in",
                        "addressdetails": 1,
                    },
                )
                response.raise_for_status()
                payload = response.json()
        except (httpx.HTTPError, ValueError) as error:
            raise MappedHospitalLookupError from error

        if not isinstance(payload, list):
            raise MappedHospitalLookupError
        facilities: list[dict[str, Any]] = []
        seen: set[str] = set()
        for item in payload:
            if not isinstance(item, dict):
                continue
            try:
                latitude = float(item["lat"])
                longitude = float(item["lon"])
            except (KeyError, TypeError, ValueError):
                continue
            name = str(item.get("name") or item.get("display_name", "").split(",")[0]).strip()
            osm_type = str(item.get("osm_type") or "node")
            osm_id = str(item.get("osm_id") or item.get("place_id") or "")
            if not name or not osm_id:
                continue
            osm_key = f"{osm_type}-{osm_id}"
            if osm_key in seen:
                continue
            seen.add(osm_key)
            facilities.append(
                {
                    "id": f"osm-{osm_key}",
                    "name": name,
                    "address": str(item.get("display_name") or "Address not listed on OpenStreetMap"),
                    "latitude": latitude,
                    "longitude": longitude,
                    "data_source": "openstreetmap_nominatim_unverified",
                    "source_updated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                    "emergency_phone": None,
                    "directions_url": f"https://www.openstreetmap.org/{osm_type}/{osm_id}",
                    "capabilities": {
                        "icu": False,
                        "antivenom": False,
                        "antivenom_vials": 0,
                        "ventilators": 0,
                        "emergency_24x7": False,
                        "toxicologist_on_duty": False,
                        "facility_type": "OpenStreetMap listing; services unverified",
                    },
                }
            )

        if len(_cache) >= _CACHE_MAX_ITEMS:
            expired = [cache_key for cache_key, (expires, _) in _cache.items() if expires <= time.monotonic()]
            for cache_key in expired:
                _cache.pop(cache_key, None)
            if len(_cache) >= _CACHE_MAX_ITEMS:
                _cache.pop(next(iter(_cache)))
        _cache[key] = (time.monotonic() + _CACHE_TTL_SECONDS, facilities)
        return facilities
