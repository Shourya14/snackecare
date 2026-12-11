from __future__ import annotations

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field


class ApiModel(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class RegistrationInput(ApiModel):
    hospital_id: UUID
    driver_name: str = Field(min_length=2, max_length=120, pattern=r".*\S.*")
    vehicle_number: str = Field(min_length=3, max_length=32, pattern=r".*\S.*")
    verification_reference: str = Field(min_length=3, max_length=120, pattern=r".*\S.*")


class ReviewInput(ApiModel):
    status: Literal["approved", "rejected", "revoked"]


class TripCreate(ApiModel):
    hospital_id: UUID
    latitude: float = Field(ge=-90, le=90, allow_inf_nan=False)
    longitude: float = Field(ge=-180, le=180, allow_inf_nan=False)
    share_pickup_consent: Literal[True]


class AssignmentInput(ApiModel):
    driver_id: UUID


class StatusInput(ApiModel):
    status: Literal["en_route", "arrived", "onboard", "completed", "cancelled"]
    cancellation_reason: str | None = Field(default=None, max_length=250)


class LocationInput(ApiModel):
    latitude: float = Field(ge=-90, le=90, allow_inf_nan=False)
    longitude: float = Field(ge=-180, le=180, allow_inf_nan=False)
    accuracy_m: float = Field(ge=0, le=1000, allow_inf_nan=False)
    captured_at: AwareDatetime


class AvailabilityInput(ApiModel):
    availability: Literal["offline", "available"]


class EtaEstimate(ApiModel):
    distance_km: float = Field(ge=0, allow_inf_nan=False)
    estimated_minutes: int = Field(ge=1)
    formula: Literal["straight_line_30kmh"] = "straight_line_30kmh"
    disclaimer: str = "rough estimate, not a routing result"


class ActiveOfferView(ApiModel):
    id: UUID
    driver_name: str | None = None
    vehicle_number: str | None = None
    distance_km: float = Field(ge=0, allow_inf_nan=False)
    expires_at: datetime
    seconds_remaining: int = Field(ge=0)


class TripView(ApiModel):
    id: UUID
    hospital_id: UUID
    hospital_name: str | None = None
    driver_id: UUID | None = None
    status: Literal[
        "requested", "offered", "assigned", "en_route", "arrived", "onboard",
        "completed", "cancelled", "no_driver",
    ]
    needs_dispatcher: bool = False
    pickup_latitude: float | None = None
    pickup_longitude: float | None = None
    latitude: float | None = None
    longitude: float | None = None
    accuracy_m: float | None = None
    captured_at: datetime | None = None
    received_at: datetime | None = None
    created_at: datetime
    is_patient: bool = False
    is_driver: bool = False
    driver_name: str | None = None
    vehicle_number: str | None = None
    location_stale: bool = True
    eta: EtaEstimate | None = None
    active_offer: ActiveOfferView | None = None
    safety_notice: str = (
        "SnakeCare registered hospital fleet only — not connected to 108/112 dispatch."
    )


class DriverProfileView(ApiModel):
    id: UUID
    user_id: UUID
    hospital_id: UUID
    hospital_name: str | None = None
    driver_name: str
    vehicle_number: str
    status: Literal["pending", "approved", "rejected", "revoked"]
    verification_reference: str
    availability: Literal["offline", "available", "busy"]
    latitude: float | None = None
    longitude: float | None = None
    accuracy_m: float | None = None
    location_captured_at: datetime | None = None
    location_fresh: bool = False


class DispatchOfferView(ApiModel):
    id: UUID
    trip_id: UUID
    hospital_id: UUID
    hospital_name: str | None = None
    status: Literal["pending", "accepted", "declined", "expired", "superseded"]
    pickup_latitude: float | None = None
    pickup_longitude: float | None = None
    distance_km: float = Field(ge=0, allow_inf_nan=False)
    eta: EtaEstimate | None = None
    expires_at: datetime
    seconds_remaining: int = Field(ge=0)
    created_at: datetime
