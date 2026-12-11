from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import UUID

import pytest
from sqlalchemy import select

from app.modules.ambulance_tracking.models import DriverRegistration, TrackingOffer
from app.modules.auth.models import User
from test_auth import auth_client, exchange


async def _prepare_dispatch(client):
    admin = await exchange(client, "admin-token-with-valid-length")
    manager = await exchange(client, "dispatch-manager-token-valid-length")
    patient = await exchange(client, "dispatch-patient-token-valid-length")
    other_patient = await exchange(client, "dispatch-other-patient-token-valid-length")
    first_driver = await exchange(client, "dispatch-driver-one-token-valid-length")
    second_driver = await exchange(client, "dispatch-driver-two-token-valid-length")
    stranger = await exchange(client, "dispatch-stranger-token-valid-length")
    headers = {
        key: {"Authorization": f"Bearer {value['access_token']}"}
        for key, value in {
            "admin": admin,
            "manager": manager,
            "patient": patient,
            "other_patient": other_patient,
            "first_driver": first_driver,
            "second_driver": second_driver,
            "stranger": stranger,
        }.items()
    }
    promoted = await client.patch(
        f"/api/v1/auth/users/{manager['user']['id']}/role",
        headers=headers["admin"],
        json={"role": "hospital_admin", "hospital_employee_id": "DISPATCH-HOSP-01"},
    )
    assert promoted.status_code == 200, promoted.text
    manager = await exchange(client, "dispatch-manager-token-valid-length")
    headers["manager"] = {"Authorization": f"Bearer {manager['access_token']}"}
    refreshed_drivers = []
    for index, driver in enumerate((first_driver, second_driver), start=1):
        async with client._transport.app.state.database.session_factory() as session:
            user = await session.get(User, UUID(driver["user"]["id"]))
            assert user is not None
            user.role = "ambulance_crew"
            user.ambulance_employee_id = f"DISPATCH-DRIVER-{index}"
            await session.commit()
        driver_label = "one" if index == 1 else "two"
        refreshed_drivers.append(
            await exchange(client, f"dispatch-driver-{driver_label}-token-valid-length")
        )
        headers["first_driver" if index == 1 else "second_driver"] = {
            "Authorization": f"Bearer {refreshed_drivers[-1]['access_token']}"
        }
    now = datetime.now(UTC).isoformat()
    hospital_response = await client.post(
        "/api/v1/hospital-coordination/facilities",
        headers=headers["manager"],
        json={
            "name": "Dispatch Test Hospital",
            "address": "Test Road",
            "city": "Pune",
            "latitude": 18.52,
            "longitude": 73.85,
            "data_source": "hospital_reported",
            "source_updated_at": now,
            "capabilities": {"data_source": "hospital_reported", "verified_at": now},
        },
    )
    assert hospital_response.status_code == 201, hospital_response.text
    hospital_id = hospital_response.json()["id"]
    driver_ids: list[str] = []
    for index, key in enumerate(("first_driver", "second_driver"), start=1):
        registered = await client.post(
            "/api/v1/ambulance-tracking/drivers",
            headers=headers[key],
            json={
                "hospital_id": hospital_id,
                "driver_name": f"Dispatch Driver {index}",
                "vehicle_number": f"TEST{index:03d}",
                "verification_reference": f"EMP-{index}",
            },
        )
        assert registered.status_code == 201, registered.text
        driver_id = registered.json()["id"]
        driver_ids.append(driver_id)
        approved = await client.post(
            f"/api/v1/ambulance-tracking/drivers/{driver_id}/review",
            headers=headers["manager"],
            json={"status": "approved"},
        )
        assert approved.status_code == 200, approved.text
        location = await client.post(
            "/api/v1/ambulance-tracking/driver/location",
            headers=headers[key],
            json={
                "latitude": 18.5200 + index * 0.001,
                "longitude": 73.8500,
                "accuracy_m": 8,
                "captured_at": now,
            },
        )
        assert location.status_code == 200, location.text
    return headers, hospital_id, driver_ids


@pytest.mark.asyncio
async def test_nearest_fresh_driver_gets_offer_and_offers_are_private() -> None:
    async with auth_client() as client:
        headers, hospital_id, driver_ids = await _prepare_dispatch(client)
        # Make the farther driver's fix stale. The nearest fresh driver must be selected.
        async with client._transport.app.state.database.session_factory() as session:
            farther = await session.get(DriverRegistration, UUID(driver_ids[1]))
            assert farther is not None
            farther.location_captured_at = datetime.now(UTC) - timedelta(minutes=5)
            await session.commit()
        response = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.5201,
                "longitude": 73.8500,
                "share_pickup_consent": True,
            },
        )
        assert response.status_code == 201, response.text
        assert response.json()["status"] == "offered"
        assert response.json()["driver_id"] == driver_ids[0]
        active_offer = response.json()["active_offer"]
        created_at = datetime.fromisoformat(response.json()["created_at"].replace("Z", "+00:00"))
        expires_at = datetime.fromisoformat(active_offer["expires_at"].replace("Z", "+00:00"))
        assert (expires_at - created_at).total_seconds() == pytest.approx(45, abs=2)
        assert active_offer["rank"] == 1
        first_offers = await client.get(
            "/api/v1/ambulance-tracking/driver/offers", headers=headers["first_driver"]
        )
        second_offers = await client.get(
            "/api/v1/ambulance-tracking/driver/offers", headers=headers["second_driver"]
        )
        assert first_offers.status_code == 200
        assert len(first_offers.json()) == 1
        assert second_offers.status_code == 200
        assert second_offers.json() == []


@pytest.mark.asyncio
async def test_offer_expiry_cascades_then_marks_no_driver() -> None:
    async with auth_client() as client:
        headers, hospital_id, driver_ids = await _prepare_dispatch(client)
        created = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.5201,
                "longitude": 73.8500,
                "share_pickup_consent": True,
            },
        )
        assert created.status_code == 201, created.text
        trip_id = UUID(created.json()["id"])
        async with client._transport.app.state.database.session_factory() as session:
            offer = await session.scalar(
                select(TrackingOffer).where(TrackingOffer.trip_id == trip_id)
            )
            assert offer is not None
            offer.expires_at = datetime.now(UTC) - timedelta(seconds=1)
            await session.commit()
        second_offers = await client.get(
            "/api/v1/ambulance-tracking/driver/offers", headers=headers["second_driver"]
        )
        assert second_offers.status_code == 200
        assert len(second_offers.json()) == 1
        assert second_offers.json()[0]["status"] == "pending"
        async with client._transport.app.state.database.session_factory() as session:
            second_offer = await session.scalar(
                select(TrackingOffer).where(
                    TrackingOffer.trip_id == trip_id, TrackingOffer.status == "pending"
                )
            )
            assert second_offer is not None
            second_offer.expires_at = datetime.now(UTC) - timedelta(seconds=1)
            await session.commit()
        trip_view = await client.get(
            f"/api/v1/ambulance-tracking/trips/{trip_id}", headers=headers["patient"]
        )
        assert trip_view.status_code == 200
        assert trip_view.json()["status"] == "no_driver"
        assert trip_view.json()["needs_dispatcher"] is True


@pytest.mark.asyncio
async def test_accept_assigns_driver_double_accept_and_illegal_transition_rejected() -> None:
    async with auth_client() as client:
        headers, hospital_id, driver_ids = await _prepare_dispatch(client)
        created = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.5201,
                "longitude": 73.8500,
                "share_pickup_consent": True,
            },
        )
        assert created.status_code == 201, created.text
        offer_id = created.json()["active_offer"]["id"]
        accepted = await client.post(
            f"/api/v1/ambulance-tracking/offers/{offer_id}/accept",
            headers=headers["first_driver"],
        )
        assert accepted.status_code == 200, accepted.text
        assert accepted.json()["status"] == "assigned"
        assert accepted.json()["driver_id"] == driver_ids[0]
        profile = await client.get(
            "/api/v1/ambulance-tracking/driver/me", headers=headers["first_driver"]
        )
        assert profile.status_code == 200
        assert profile.json()["availability"] == "busy"
        repeated = await client.post(
            f"/api/v1/ambulance-tracking/offers/{offer_id}/accept",
            headers=headers["first_driver"],
        )
        assert repeated.status_code == 409
        illegal = await client.post(
            f"/api/v1/ambulance-tracking/trips/{created.json()['id']}/status",
            headers=headers["first_driver"],
            json={"status": "completed"},
        )
        assert illegal.status_code == 409


@pytest.mark.asyncio
async def test_patient_cannot_read_another_patients_trip() -> None:
    async with auth_client() as client:
        headers, hospital_id, _ = await _prepare_dispatch(client)
        first = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.52,
                "longitude": 73.85,
                "share_pickup_consent": True,
            },
        )
        second = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["other_patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.53,
                "longitude": 73.86,
                "share_pickup_consent": True,
            },
        )
        assert first.status_code == 201, first.text
        assert second.status_code == 201, second.text
        denied = await client.get(
            f"/api/v1/ambulance-tracking/trips/{second.json()['id']}",
            headers=headers["patient"],
        )
        assert denied.status_code == 403


@pytest.mark.asyncio
async def test_no_eligible_driver_escalates_to_dispatcher() -> None:
    async with auth_client() as client:
        headers, hospital_id, driver_ids = await _prepare_dispatch(client)
        async with client._transport.app.state.database.session_factory() as session:
            for driver_id in driver_ids:
                driver = await session.get(DriverRegistration, UUID(driver_id))
                assert driver is not None
                driver.availability = "offline"
            await session.commit()
        created = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.5201,
                "longitude": 73.8500,
                "share_pickup_consent": True,
            },
        )
        assert created.status_code == 201, created.text
        assert created.json()["status"] == "no_driver"
        assert created.json()["needs_dispatcher"] is True
        assert created.json().get("active_offer") is None


@pytest.mark.asyncio
async def test_declining_offer_cascades_to_next_ranked_driver() -> None:
    async with auth_client() as client:
        headers, hospital_id, driver_ids = await _prepare_dispatch(client)
        created = await client.post(
            "/api/v1/ambulance-tracking/trips",
            headers=headers["patient"],
            json={
                "hospital_id": hospital_id,
                "latitude": 18.5201,
                "longitude": 73.8500,
                "share_pickup_consent": True,
            },
        )
        assert created.status_code == 201, created.text
        first_offer_id = created.json()["active_offer"]["id"]
        declined = await client.post(
            f"/api/v1/ambulance-tracking/offers/{first_offer_id}/decline",
            headers=headers["first_driver"],
        )
        assert declined.status_code == 200, declined.text
        assert declined.json()["status"] == "offered"
        assert declined.json()["driver_id"] == driver_ids[1]
        next_offers = await client.get(
            "/api/v1/ambulance-tracking/driver/offers", headers=headers["second_driver"]
        )
        assert next_offers.status_code == 200
        assert len(next_offers.json()) == 1
        assert next_offers.json()[0]["rank"] == 2
