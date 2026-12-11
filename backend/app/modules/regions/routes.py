from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from fastapi import APIRouter, HTTPException

router = APIRouter(prefix="/regions", tags=["regional identification"])
PACK_DIR = Path(__file__).resolve().parents[4] / "ml" / "regions"


def _packs() -> list[dict[str, Any]]:
    result: list[dict[str, Any]] = []
    for path in sorted(PACK_DIR.glob("IN-*.json")):
        pack = json.loads(path.read_text(encoding="utf-8"))
        result.append({"code": pack["region"]["code"], "name": pack["region"]["name"], "species_count": len(pack["species"])})
    return result


@router.get("")
async def list_regions() -> dict[str, Any]:
    """Return available region pack metadata; this endpoint accepts no coordinates."""
    return {"regions": _packs()}


@router.get("/{code}/species")
async def list_region_species(code: str) -> dict[str, Any]:
    """Return an advisory region pack species list and its provenance."""
    if not code.startswith("IN-") or "/" in code or "\\" in code:
        raise HTTPException(status_code=404, detail="Region pack not found")
    path = PACK_DIR / f"{code}.json"
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Region pack not found")
    return json.loads(path.read_text(encoding="utf-8"))
