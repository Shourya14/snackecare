from __future__ import annotations

from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.auth.domain import UserRole
from app.modules.auth.models import User
from app.modules.doctor_workspace.schemas import (
    AuthorizedPatientView,
    DoctorHospitalView,
    DoctorPreAlertView,
    DoctorProfileView,
    DoctorWorkspaceView,
)
from app.modules.hospital_coordination.models import HospitalFacility, HospitalPreAlert
from app.modules.medical_passport.models import MedicalPassport, PassportAccessGrant
from app.modules.medical_passport.repository import SqlAlchemyMedicalPassportRepository
from app.modules.medical_passport.service import MedicalPassportService


class DoctorWorkspaceError(Exception):
    status_code = 400
    detail = "The doctor workspace request could not be completed."


class DoctorWorkspaceForbidden(DoctorWorkspaceError):
    status_code = 403
    detail = "Only an affiliated doctor may access this workspace operation."


class DoctorWorkspaceNotFound(DoctorWorkspaceError):
    status_code = 404
    detail = "The requested pre-alert is unavailable."


class DoctorWorkspaceConflict(DoctorWorkspaceError):
    status_code = 409
    detail = "The pre-alert has already been responded to or has expired."


class DoctorWorkspaceService:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session
        self.passport_service = MedicalPassportService(
            SqlAlchemyMedicalPassportRepository(session)
        )

    async def workspace(self, actor: User) -> DoctorWorkspaceView:
        self._require_doctor(actor)
        hospital_id = self._affiliated_hospital_id(actor)
        hospital = (
            await self.session.get(HospitalFacility, hospital_id)
            if hospital_id is not None
            else None
        )
        if hospital is not None and not hospital.is_active:
            hospital = None

        now = datetime.now(UTC)
        grant_rows = await self.session.execute(
            select(PassportAccessGrant, MedicalPassport, User)
            .join(
                MedicalPassport,
                MedicalPassport.user_id == PassportAccessGrant.patient_user_id,
            )
            .join(User, User.id == PassportAccessGrant.patient_user_id)
            .where(
                PassportAccessGrant.grantee_user_id == actor.id,
                PassportAccessGrant.revoked_at.is_(None),
                PassportAccessGrant.expires_at > now,
            )
            .order_by(PassportAccessGrant.created_at.desc())
        )
        authorized_patients: list[AuthorizedPatientView] = []
        for grant, passport, patient in grant_rows.all():
            # Reuse the existing per-request authorization and audit path. The returned
            # passport is deliberately discarded; this workspace exposes metadata only.
            await self.passport_service.read_patient(actor, patient.id, request_id=None)
            authorized_patients.append(
                AuthorizedPatientView(
                    grant_id=grant.id,
                    patient_user_id=patient.id,
                    health_id=passport.health_id,
                    patient_name=passport.full_name or patient.display_name,
                    blood_group=passport.blood_group,
                    granted_at=grant.created_at,
                    expires_at=grant.expires_at,
                )
            )

        alerts: list[HospitalPreAlert] = []
        if hospital is not None:
            alerts = list(
                await self.session.scalars(
                    select(HospitalPreAlert)
                    .where(HospitalPreAlert.hospital_id == hospital.id)
                    .order_by(HospitalPreAlert.created_at.desc())
                    .limit(100)
                )
            )

        return DoctorWorkspaceView(
            doctor=DoctorProfileView(
                id=actor.id,
                display_name=actor.display_name,
                email=actor.email,
                role=actor.role,
            ),
            hospital=(
                DoctorHospitalView(
                    id=hospital.id,
                    name=hospital.name,
                    address=hospital.address,
                    city=hospital.city,
                )
                if hospital is not None
                else None
            ),
            authorized_patients=authorized_patients,
            pre_alerts=[DoctorPreAlertView.model_validate(alert) for alert in alerts],
        )

    async def acknowledge_pre_alert(
        self, actor: User, alert_id: UUID, response_note: str | None
    ) -> HospitalPreAlert:
        self._require_doctor(actor)
        hospital_id = self._affiliated_hospital_id(actor)
        if hospital_id is None:
            raise DoctorWorkspaceForbidden
        alert = await self.session.scalar(
            select(HospitalPreAlert)
            .where(
                HospitalPreAlert.id == alert_id,
                HospitalPreAlert.hospital_id == hospital_id,
            )
            .with_for_update()
        )
        if alert is None:
            raise DoctorWorkspaceNotFound
        now = datetime.now(UTC)
        expires_at = self._as_utc(alert.expires_at)
        if alert.status != "pending" or expires_at <= now:
            raise DoctorWorkspaceConflict
        alert.status = "acknowledged"
        alert.responded_by_user_id = actor.id
        alert.responded_at = now
        alert.response_note = response_note.strip() if response_note else None
        await self.session.commit()
        await self.session.refresh(alert)
        return alert

    @staticmethod
    def _require_doctor(actor: User) -> None:
        if actor.role != UserRole.DOCTOR.value:
            raise DoctorWorkspaceForbidden

    @staticmethod
    def _affiliated_hospital_id(actor: User) -> UUID | None:
        value = getattr(actor, "affiliated_hospital_id", None)
        return value if isinstance(value, UUID) else None

    @staticmethod
    def _as_utc(value: datetime) -> datetime:
        return value.replace(tzinfo=UTC) if value.tzinfo is None else value.astimezone(UTC)
