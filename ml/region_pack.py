"""Runtime validation helpers for versioned offline region packs."""
from __future__ import annotations

from typing import Any

from pydantic import BaseModel, ConfigDict, Field, ValidationError


class RegionMetadata(BaseModel):
    model_config = ConfigDict(extra="forbid")
    code: str
    name: str
    state_code: str
    district_code: str


class DecisionQuestion(BaseModel):
    model_config = ConfigDict(extra="forbid")
    id: str
    prompt: str
    answers: list[str] = Field(min_length=2)


class RegionPack(BaseModel):
    model_config = ConfigDict(extra="allow")
    schema_version: int = Field(ge=1)
    region: RegionMetadata
    species: list[dict[str, Any]]
    look_alike_groups: list[dict[str, Any]]
    decision_questions: list[DecisionQuestion] = Field(min_length=4, max_length=6)
    sources: list[str] = Field(default_factory=list)


def validate_region_pack(payload: dict[str, Any]) -> RegionPack:
    pack = RegionPack.model_validate(payload)
    required_species_fields = {
        "species_id", "status", "medical_significance", "common_names", "visual_features",
        "size", "habitat", "active_time", "photo", "attribution",
    }
    for species in pack.species:
        missing = required_species_fields.difference(species)
        if missing:
            raise ValueError(f"species entry is missing required fields: {sorted(missing)}")
        if species["status"] not in {"recorded", "possible"}:
            raise ValueError("species status must be recorded or possible")
    return pack


__all__ = ["RegionPack", "ValidationError", "validate_region_pack"]
