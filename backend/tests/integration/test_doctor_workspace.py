from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import UUID

import pytest

from app.modules.doctor_workspace.service import DoctorWorkspaceService
from app.modules.hospital_coordination.models import HospitalPreAlert
from app.modules.medical_passport.models import MedicalPassport, PassportAccessGrant
from app.modules.snakebite_emergency.models import SnakebiteEmergency
from test_auth import auth_client, exchange


async def _promote_doctor(client, admin_headers, doctor_session):
    response = await client.patch(
        f"/api/v1/auth/users/{doctor_session['user']['id']}/role",
        headers=admin_headers,
        json={"role": "doctor"},
    )
    assert response.status_code == 200, response.text
    refreshed = await exchange(client, "workspace-doctor-token-valid-length")
    return {"Authorization": f"Bearer {refreshed['access_token']}"}


@pytest.mark.asyncio
async def test_doctor_workspace_includes_only_active_access_grants() -> None:
    async with auth_client() as client:
        admin = await exchange(client, "admin-token-with-valid-length")
        admin_headers = {"Authorization": f"Bearer {admin['access_token']}"}
        doctor = await exchange(client, "workspace-doctor-token-valid-length")
        doctor_headers = await _promote_doctor(client, admin_headers, doctor)
        patients = [
            await exchange(client, f"workspace-patient-{index}-token-valid-length")
            for index in range(1, 4)
        ]
        now = datetime.now(UTC)
        async with client._transport.app.state.database.session_factory() as session:
            for index, patient in enumerate(patients, start=1):
                patient_id = UUID(patient["user"]["id"])
                session.add(
                    MedicalPassport(
                        user_id=patient_id,
                        full_name=f"Test Patient {index}",
                        biological_sex="not_disclosed",
                        blood_group="unknown",
                    )
                )
                session.add(
                    PassportAccessGrant(
                        patient_user_id=patient_id,
                        grantee_user_id=UUID(doctor["user"]["id"]),
                        expires_at=(now + timedelta(hours=1)
                                    if index != 2 else now - timedelta(hours=1)),
                        revoked_at=(now if index == 3 else None),
                    )
                )
            await session.commit()
        response = await client.get("/api/v1/doctor/workspace", headers=doctor_headers)
        assert response.status_code == 200, response.text
        authorized = response.json()["authorized_patients"]
        assert len(authorized) == 1
        assert authorized[0]["patient_name"] == "Test Patient 1"
        assert "disclaimer" in response.json()


@pytest.mark.asyncio
async def test_non_doctor_cannot_access_doctor_workspace() -> None:
    async with auth_client() as client:
        patient = await exchange(client, "workspace-non-doctor-token-valid-length")
        response = await client.get(
            "/api/v1/doctor/workspace",
            headers={"Authorization": f"Bearer {patient['access_token']}"},
        )
        assert response.status_code == 403


@pytest.mark.asyncio
async def test_doctor_acknowledges_pre_alert_once(monkeypatch) -> None:
    async with auth_client() as client:
        admin = await exchange(client, "admin-token-with-valid-length")
        admin_headers = {"Authorization": f"Bearer {admin['access_token']}"}
        manager = await exchange(client, "workspace-manager-token-valid-length")
        manager_promoted = await client.patch(
            f"/api/v1/auth/users/{manager['user']['id']}/role",
            headers=admin_headers,
            json={"role": "hospital_admin", "hospital_employee_id": "WORKSPACE-HOSP-01"},
        )
        assert manager_promoted.status_code == 200, manager_promoted.text
        manager = await exchange(client, "workspace-manager-token-valid-length")
        doctor = await exchange(client, "workspace-doctor-token-valid-length")
        doctor_headers = await _promote_doctor(client, admin_headers, doctor)
        patient = await exchange(client, "workspace-alert-patient-token-valid-length")
        now = datetime.now(UTC)
        hospital_response = await client.post(
            "/api/v1/hospital-coordination/facilities",
            headers={"Authorization": f"Bearer {manager['access_token']}"},
            json={
                "name": "Doctor Workspace Hospital",
                "address": "Test Road",
                "city": "Pune",
                "latitude": 18.52,
                "longitude": 73.85,
                "data_source": "hospital_reported",
                "source_updated_at": now.isoformat(),
                "capabilities": {
                    "data_source": "hospital_reported",
                    "verified_at": now.isoformat(),
                },
            },
        )
        assert hospital_response.status_code == 201, hospital_response.text
        hospital_id = UUID(hospital_response.json()["id"])
        async with client._transport.app.state.database.session_factory() as session:
            emergency = SnakebiteEmergency(
                owner_user_id=UUID(patient["user"]["id"]),
                occurred_at=now,
                bite_site="unknown",
                symptoms=[],
                consciousness="unknown",
                urgency="unknown",
                explanation=[],
                immediate_actions=[],
                first_aid_steps=[],
                actions_to_avoid=[],
                ruleset_version="test",
                guidance_version="test",
                assessment_notice="Test data only.",
            )
            session.add(emergency)
            await session.flush()
            alert = HospitalPreAlert(
                owner_user_id=UUID(patient["user"]["id"]),
                emergency_id=emergency.id,
                hospital_id=hospital_id,
                shared_payload={},
                status="pending",
                expires_at=now + timedelta(hours=1),
                notice="Test pre-alert",
            )
            session.add(alert)
            await session.commit()
            alert_id = alert.id
        # Step 4's User model currently has no persisted affiliated_hospital_id.
        # Isolate the route behavior while supplying the contract's affiliation.
        monkeypatch.setattr(
            DoctorWorkspaceService,
            "_affiliated_hospital_id",
            staticmethod(lambda actor: hospital_id),
        )
        acknowledged = await client.post(
            f"/api/v1/doctor/pre-alerts/{alert_id}/acknowledge",
            headers=doctor_headers,
            json={"response_note": "Received for review."},
        )
        assert acknowledged.status_code == 200, acknowledged.text
        assert acknowledged.json()["status"] == "acknowledged"
        repeated = await client.post(
            f"/api/v1/doctor/pre-alerts/{alert_id}/acknowledge",
            headers=doctor_headers,
            json={"response_note": "Second response."},
        )
        assert repeated.status_code == 409
