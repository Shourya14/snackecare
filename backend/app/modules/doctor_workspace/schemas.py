from __future__ import annotations

from datetime import datetime
from typing import Any
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


class DoctorProfileView(BaseModel):
    id: UUID
    display_name: str | None
    email: str | None
    role: str


class DoctorHospitalView(BaseModel):
    id: UUID
    name: str
    address: str
    city: str | None


class AuthorizedPatientView(BaseModel):
    grant_id: UUID
    patient_user_id: UUID
    health_id: UUID
    patient_name: str | None
    blood_group: str
    granted_at: datetime
    expires_at: datetime


class DoctorPreAlertView(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    emergency_id: UUID
    hospital_id: UUID
    status: str
    notice: str
    shared_payload: dict[str, Any]
    expires_at: datetime
    created_at: datetime
    responded_at: datetime | None
    response_note: str | None


class DoctorWorkspaceView(BaseModel):
    doctor: DoctorProfileView
    hospital: DoctorHospitalView | None
    authorized_patients: list[AuthorizedPatientView]
    pre_alerts: list[DoctorPreAlertView]
    disclaimer: str = (
        "Patient-reported Medical Passport records only. Verify clinically before treatment."
    )


class PreAlertAcknowledgeInput(BaseModel):
    response_note: str | None = Field(default=None, max_length=500)


class PreAlertAcknowledgedView(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    emergency_id: UUID
    hospital_id: UUID
    status: str
    notice: str
    shared_payload: dict[str, Any]
    expires_at: datetime
    created_at: datetime
    responded_by_user_id: UUID | None
    responded_at: datetime | None
    response_note: str | None
