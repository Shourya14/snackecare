from __future__ import annotations

from datetime import UTC, datetime
from typing import Any, Literal
from uuid import UUID

from fastapi import APIRouter, HTTPException, Query, Response
from sqlalchemy import false, or_, select
from sqlalchemy.exc import IntegrityError

from app.api.dependencies import DatabaseSession
from app.modules.ambulance_tracking import service
from app.modules.ambulance_tracking.models import DriverRegistration, TrackingOffer, TrackingTrip
from app.modules.ambulance_tracking.schemas import (
    AssignmentInput,
    AvailabilityInput,
    DispatchOfferView,
    DriverProfileView,
    LocationInput,
    RegistrationInput,
    ReviewInput,
    StatusInput,
    TripCreate,
    TripView,
)
from app.modules.auth.dependencies import CurrentUser
from app.modules.hospital_coordination.models import HospitalFacility

router = APIRouter(prefix="/ambulance-tracking", tags=["ambulance-tracking"])


def _translate(exc: service.DispatchError) -> HTTPException:
    return HTTPException(status_code=exc.status_code, detail=exc.detail)


async def _run(operation: Any) -> Any:
    try:
        return await operation
    except service.DispatchError as exc:
        raise _translate(exc) from exc


async def _process_expired(session: DatabaseSession) -> None:
    expired = await _run(service.expire_stale_offers(session))
    if expired:
        await _commit(session)


async def _commit(session: DatabaseSession) -> None:
    try:
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        raise HTTPException(409, "An active trip or driver registration already exists.") from exc


async def _hospital(session: DatabaseSession, hospital_id: UUID) -> HospitalFacility:
    facility = await session.get(HospitalFacility, hospital_id)
    if facility is None or not facility.is_active or facility.managed_by_user_id is None:
        raise HTTPException(404, "Hospital must be active and managed by a verified authority.")
    return facility


def can_manage(user: CurrentUser, facility: HospitalFacility) -> bool:
    """Return whether the actor has authority over this hospital.

    Hospital administrators use the managed-by relationship; dispatchers use
    their explicit hospital affiliation; government administrators are global.
    """
    if user.role == "government_admin":
        return True
    if user.role == "hospital_admin":
        return facility.managed_by_user_id == user.id
    if user.role == "ambulance_dispatcher":
        return getattr(user, "affiliated_hospital_id", None) == facility.id
    return False


async def _approved_driver(session: DatabaseSession, user: CurrentUser) -> DriverRegistration:
    driver = await session.scalar(
        select(DriverRegistration).where(DriverRegistration.user_id == user.id)
    )
    if driver is None:
        raise HTTPException(404, "Driver registration not found.")
    if driver.status != "approved":
        raise HTTPException(403, "Approved driver registration is required.")
    return driver


async def _profile(session: DatabaseSession, driver: DriverRegistration) -> dict[str, Any]:
    facility = await session.get(HospitalFacility, driver.hospital_id)
    captured = driver.location_captured_at
    if captured is not None and captured.tzinfo is None:
        captured = captured.replace(tzinfo=UTC)
    fresh = bool(
        captured is not None
        and (datetime.now(UTC) - captured).total_seconds() < 120
        and (datetime.now(UTC) - captured).total_seconds() >= -10
    )
    return {
        "id": driver.id,
        "user_id": driver.user_id,
        "hospital_id": driver.hospital_id,
        "hospital_name": facility.name if facility else None,
        "driver_name": driver.driver_name,
        "vehicle_number": driver.vehicle_number,
        "status": driver.status,
        "verification_reference": driver.verification_reference,
        "availability": driver.availability,
        "latitude": driver.latitude,
        "longitude": driver.longitude,
        "accuracy_m": driver.accuracy_m,
        "location_captured_at": driver.location_captured_at,
        "location_fresh": fresh,
    }


async def _trip_view(
    session: DatabaseSession, trip: TrackingTrip, user_id: UUID
) -> dict[str, Any]:
    driver = (
        await session.get(DriverRegistration, trip.driver_id)
        if trip.driver_id is not None
        else None
    )
    facility = await session.get(HospitalFacility, trip.hospital_id)
    data: dict[str, Any] = {
        "id": trip.id,
        "hospital_id": trip.hospital_id,
        "hospital_name": facility.name if facility else None,
        "driver_id": trip.driver_id,
        "status": trip.status,
        "needs_dispatcher": trip.needs_dispatcher,
        "pickup_latitude": trip.pickup_latitude,
        "pickup_longitude": trip.pickup_longitude,
        "latitude": trip.latitude,
        "longitude": trip.longitude,
        "accuracy_m": trip.accuracy_m,
        "captured_at": trip.captured_at,
        "received_at": trip.received_at,
        "created_at": trip.created_at,
        "is_patient": trip.patient_id == user_id,
        "is_driver": bool(driver and driver.user_id == user_id),
        "safety_notice": (
            "SnakeCare registered hospital fleet only — not connected to 108/112 dispatch."
        ),
        "driver_name": driver.driver_name if driver else None,
        "vehicle_number": driver.vehicle_number if driver else None,
        "location_stale": _location_stale(trip),
        "eta": None,
        "active_offer": None,
    }
    if driver and driver.latitude is not None and driver.longitude is not None:
        target = (trip.pickup_latitude, trip.pickup_longitude)
        if trip.status == "onboard" and facility:
            target = (facility.latitude, facility.longitude)
        if target[0] is not None and target[1] is not None:
            distance = service.haversine(driver.latitude, driver.longitude, target[0], target[1])
            data["eta"] = {
                "distance_km": round(distance, 2),
                "estimated_minutes": service.eta_minutes(distance),
                "formula": "straight_line_30kmh",
                "disclaimer": "rough estimate, not a routing result",
            }
    if trip.status == "offered":
        offer = await session.scalar(
            select(TrackingOffer).where(
                TrackingOffer.trip_id == trip.id, TrackingOffer.status == "pending"
            )
        )
        if offer is not None:
            offer_driver = await session.get(DriverRegistration, offer.driver_id)
            expires_at = offer.expires_at
            if expires_at.tzinfo is None:
                expires_at = expires_at.replace(tzinfo=UTC)
            remaining = max(0, round((expires_at - datetime.now(UTC)).total_seconds()))
            data["active_offer"] = {
                "id": offer.id,
                "driver_name": offer_driver.driver_name if offer_driver else None,
                "vehicle_number": offer_driver.vehicle_number if offer_driver else None,
                "distance_km": offer.distance_km,
                "expires_at": offer.expires_at,
                "seconds_remaining": remaining,
            }
            # While an offer is pending, trip.driver_id is intentionally unset.
            # Use the offered driver's current coordinates for the TripView ETA.
            if (
                offer_driver is not None
                and offer_driver.latitude is not None
                and offer_driver.longitude is not None
                and trip.pickup_latitude is not None
                and trip.pickup_longitude is not None
            ):
                distance = service.haversine(
                    offer_driver.latitude,
                    offer_driver.longitude,
                    trip.pickup_latitude,
                    trip.pickup_longitude,
                )
                data["eta"] = {
                    "distance_km": round(distance, 2),
                    "estimated_minutes": service.eta_minutes(distance),
                    "formula": "straight_line_30kmh",
                    "disclaimer": "rough estimate, not a routing result",
                }
    return data


def _location_stale(trip: TrackingTrip) -> bool:
    if trip.captured_at is None or trip.status in {"completed", "cancelled", "no_driver"}:
        return True
    captured = trip.captured_at
    if captured.tzinfo is None:
        captured = captured.replace(tzinfo=UTC)
    return (datetime.now(UTC) - captured).total_seconds() > 60


async def _offer_view(session: DatabaseSession, offer: TrackingOffer) -> dict[str, Any]:
    trip = await session.get(TrackingTrip, offer.trip_id)
    facility = await session.get(HospitalFacility, offer.hospital_id)
    expires_at = offer.expires_at
    if expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=UTC)
    remaining = max(0, round((expires_at - datetime.now(UTC)).total_seconds()))
    eta = None
    if trip and trip.pickup_latitude is not None and trip.pickup_longitude is not None:
        driver = await session.get(DriverRegistration, offer.driver_id)
        if driver and driver.latitude is not None and driver.longitude is not None:
            eta = {
                "distance_km": round(offer.distance_km, 2),
                "estimated_minutes": service.eta_minutes(offer.distance_km),
                "formula": "straight_line_30kmh",
                "disclaimer": "rough estimate, not a routing result",
            }
    return {
        "id": offer.id,
        "trip_id": offer.trip_id,
        "hospital_id": offer.hospital_id,
        "hospital_name": facility.name if facility else None,
        "status": offer.status,
        "pickup_latitude": trip.pickup_latitude if trip else None,
        "pickup_longitude": trip.pickup_longitude if trip else None,
        "distance_km": offer.distance_km,
        "eta": eta,
        "expires_at": offer.expires_at,
        "seconds_remaining": remaining,
        "created_at": offer.created_at,
    }


@router.get("/hospitals")
async def hospitals(
    session: DatabaseSession, user: CurrentUser, search: str = Query(default="", max_length=120)
) -> list[dict[str, Any]]:
    await _process_expired(session)
    del user
    rows = await session.scalars(
        select(HospitalFacility)
        .where(
            HospitalFacility.is_active.is_(True),
            HospitalFacility.managed_by_user_id.is_not(None),
            HospitalFacility.name.ilike(f"%{search}%"),
        )
        .order_by(HospitalFacility.name)
        .limit(100)
    )
    return [{"id": h.id, "name": h.name, "address": h.address} for h in rows]


@router.get("/workspace")
async def workspace(
    session: DatabaseSession, user: CurrentUser, response: Response
) -> dict[str, Any]:
    await _process_expired(session)
    response.headers["Cache-Control"] = "no-store"
    managed_query = select(HospitalFacility).where(HospitalFacility.is_active.is_(True))
    if user.role == "hospital_admin":
        managed_query = managed_query.where(HospitalFacility.managed_by_user_id == user.id)
    elif user.role == "ambulance_dispatcher":
        affiliated_id = getattr(user, "affiliated_hospital_id", None)
        managed_query = managed_query.where(
            HospitalFacility.id == affiliated_id if affiliated_id else false()
        )
    elif user.role != "government_admin":
        managed_query = managed_query.where(false())
    managed = list(await session.scalars(managed_query))
    ids = [h.id for h in managed]
    mine = await session.scalar(
        select(DriverRegistration).where(DriverRegistration.user_id == user.id)
    )
    registration_rows = await session.scalars(
        select(DriverRegistration).where(DriverRegistration.hospital_id.in_(ids))
        .order_by(DriverRegistration.created_at.desc()).limit(100)
    )
    trip_query = select(TrackingTrip).where(or_(
        TrackingTrip.patient_id == user.id,
        TrackingTrip.hospital_id.in_(ids),
        TrackingTrip.driver_id == mine.id if mine and mine.status == "approved" else false(),
    )).order_by(TrackingTrip.created_at.desc()).limit(100)
    trips = await session.scalars(trip_query)
    trip_items = [await _trip_view(session, trip, user.id) for trip in trips]
    offers: list[dict[str, Any]] = []
    if mine and mine.status == "approved":
        offer_rows = await session.scalars(
            select(TrackingOffer).where(TrackingOffer.driver_id == mine.id)
            .order_by(TrackingOffer.created_at.desc()).limit(20)
        )
        offers = [await _offer_view(session, item) for item in offer_rows]
    return {
        "registration": _driver_legacy_view(mine) if mine else None,
        "managed_hospitals": [{"id": h.id, "name": h.name} for h in managed],
        "registrations": [_driver_legacy_view(d) for d in registration_rows],
        "trips": trip_items,
        "offers": offers,
    }


def _driver_legacy_view(item: DriverRegistration) -> dict[str, Any]:
    return {key: getattr(item, key) for key in (
        "id", "hospital_id", "driver_name", "vehicle_number", "status", "verification_reference"
    )}


@router.post("/drivers", status_code=201)
async def register(
    payload: RegistrationInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    # The patient role is the documented registration fallback for the standalone
    # driver app. Privileged hospital/doctor accounts must not self-register as drivers.
    if user.role != "patient":
        raise HTTPException(403, "Only patient-fallback accounts may submit driver registration.")
    await _process_expired(session)
    await _hospital(session, payload.hospital_id)
    existing = await session.scalar(
        select(DriverRegistration).where(DriverRegistration.user_id == user.id).with_for_update()
    )
    if existing and existing.status not in {"rejected", "revoked"}:
        raise HTTPException(409, "Registration already exists; ask the hospital to review it.")
    if existing:
        for key, value in payload.model_dump().items():
            setattr(existing, key, value)
        existing.status = "pending"
        existing.reviewed_by = None
        existing.availability = "offline"
    else:
        existing = DriverRegistration(user_id=user.id, status="pending", **payload.model_dump())
        session.add(existing)
    await _commit(session)
    return _driver_legacy_view(existing)


@router.post("/drivers/{driver_id}/review")
async def review(
    driver_id: UUID, payload: ReviewInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    driver = await session.scalar(
        select(DriverRegistration).where(DriverRegistration.id == driver_id).with_for_update()
    )
    if driver is None:
        raise HTTPException(404, "Driver registration not found.")
    facility = await _hospital(session, driver.hospital_id)
    if not can_manage(user, facility) or driver.user_id == user.id:
        raise HTTPException(403, "Only this hospital's authority can review this registration.")
    active = await session.scalar(select(TrackingTrip).where(
        TrackingTrip.driver_id == driver.id,
        TrackingTrip.status.in_(service.DRIVER_ACTIVE_TRIP_STATUSES),
    ))
    if active:
        raise HTTPException(409, "Complete or cancel the active trip before changing approval.")
    driver.status = payload.status
    driver.reviewed_by = user.id
    # Legacy registrations became dispatchable immediately after hospital approval.
    driver.availability = "available" if payload.status == "approved" else "offline"
    await _commit(session)
    return _driver_legacy_view(driver)


@router.post("/trips", status_code=201, response_model=TripView)
async def request_trip(
    payload: TripCreate, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    if user.role != "patient":
        raise HTTPException(403, "Only patient accounts may request ambulance transport.")
    await _process_expired(session)
    await _hospital(session, payload.hospital_id)
    trip = await _run(service.create_trip_and_offer(
        session, patient_id=user.id, hospital_id=payload.hospital_id,
        pickup_latitude=payload.latitude, pickup_longitude=payload.longitude,
    ))
    await _commit(session)
    return await _trip_view(session, trip, user.id)


async def _authorized_trip(
    trip_id: UUID, session: DatabaseSession, user: CurrentUser
) -> tuple[TrackingTrip, DriverRegistration | None, bool]:
    trip = await session.get(TrackingTrip, trip_id)
    if trip is None:
        raise HTTPException(404, "Trip not found.")
    facility = await session.get(HospitalFacility, trip.hospital_id)
    manager = bool(facility and can_manage(user, facility))
    driver = await session.get(DriverRegistration, trip.driver_id) if trip.driver_id else None
    is_driver = bool(driver and driver.user_id == user.id and driver.status == "approved")
    if not (manager or trip.patient_id == user.id or is_driver):
        raise HTTPException(403, "This trip is not assigned to you.")
    return trip, driver, manager


@router.get("/trips", response_model=list[TripView])
async def list_trips(
    session: DatabaseSession, user: CurrentUser,
    scope: Literal["active", "history", "all"] = "all",
    limit: int = Query(default=50, ge=1, le=100),
) -> list[dict[str, Any]]:
    await _process_expired(session)
    query = select(TrackingTrip).order_by(TrackingTrip.created_at.desc()).limit(limit)
    if user.role == "patient":
        query = query.where(TrackingTrip.patient_id == user.id)
    elif user.role == "ambulance_crew":
        driver = await session.scalar(select(DriverRegistration).where(
            DriverRegistration.user_id == user.id, DriverRegistration.status == "approved"
        ))
        query = query.where(TrackingTrip.driver_id == driver.id if driver else false())
    elif user.role in {"hospital_admin", "ambulance_dispatcher", "government_admin"}:
        facilities = select(HospitalFacility.id)
        if user.role == "hospital_admin":
            facilities = facilities.where(HospitalFacility.managed_by_user_id == user.id)
        elif user.role == "ambulance_dispatcher":
            affiliated_id = getattr(user, "affiliated_hospital_id", None)
            facilities = facilities.where(
                HospitalFacility.id == affiliated_id if affiliated_id else false()
            )
        query = query.where(TrackingTrip.hospital_id.in_(facilities))
    else:
        query = query.where(false())
    if scope == "active":
        query = query.where(TrackingTrip.status.in_(service.ACTIVE_TRIP_STATUSES))
    elif scope == "history":
        query = query.where(TrackingTrip.status.in_(service.TERMINAL_TRIP_STATUSES))
    trips = await session.scalars(query)
    return [await _trip_view(session, trip, user.id) for trip in trips]


@router.get("/trips/{trip_id}", response_model=TripView)
async def get_trip(trip_id: UUID, session: DatabaseSession, user: CurrentUser) -> dict[str, Any]:
    await _process_expired(session)
    trip, _, _ = await _authorized_trip(trip_id, session, user)
    return await _trip_view(session, trip, user.id)


@router.post("/trips/{trip_id}/assign", response_model=TripView)
async def assign(
    trip_id: UUID, payload: AssignmentInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    trip = await session.get(TrackingTrip, trip_id)
    if trip is None:
        raise HTTPException(404, "Trip not found.")
    facility = await session.get(HospitalFacility, trip.hospital_id)
    if facility is None or not can_manage(user, facility):
        raise HTTPException(403, "Hospital approval is required to assign a driver.")
    assigned = await _run(
        service.assign_driver(session, trip_id=trip_id, driver_id=payload.driver_id)
    )
    await _commit(session)
    return await _trip_view(session, assigned, user.id)


@router.post("/trips/{trip_id}/status", response_model=TripView)
async def set_status(
    trip_id: UUID, payload: StatusInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    trip, _, _ = await _authorized_trip(trip_id, session, user)
    del trip
    updated = await _run(service.transition_status(
        session, trip_id=trip_id, new_status=payload.status, actor_user_id=user.id,
        actor_role=user.role, cancellation_reason=payload.cancellation_reason,
    ))
    await _commit(session)
    return await _trip_view(session, updated, user.id)


@router.post("/trips/{trip_id}/location", response_model=TripView)
async def update_location(
    trip_id: UUID, payload: LocationInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    trip, driver, _ = await _authorized_trip(trip_id, session, user)
    if driver is None or driver.user_id != user.id or driver.status != "approved":
        raise HTTPException(403, "Only the assigned approved driver can share GPS.")
    if trip.status not in {"assigned", "en_route", "arrived", "onboard"}:
        raise HTTPException(409, "Trip status does not allow location updates.")
    await _run(service.record_location(
        session, driver_id=driver.id, latitude=payload.latitude, longitude=payload.longitude,
        accuracy_m=payload.accuracy_m, captured_at=payload.captured_at,
    ))
    await _commit(session)
    refreshed = await session.get(TrackingTrip, trip_id)
    assert refreshed is not None
    return await _trip_view(session, refreshed, user.id)


@router.get("/driver/me", response_model=DriverProfileView)
async def driver_me(session: DatabaseSession, user: CurrentUser) -> dict[str, Any]:
    await _process_expired(session)
    driver = await session.scalar(
        select(DriverRegistration).where(DriverRegistration.user_id == user.id)
    )
    if driver is None:
        raise HTTPException(404, "Driver registration not found.")
    return await _profile(session, driver)


@router.patch("/driver/availability", response_model=DriverProfileView)
async def driver_availability(
    payload: AvailabilityInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    driver = await _approved_driver(session, user)
    updated = await _run(service.set_availability(
        session, driver_id=driver.id, availability=payload.availability,
    ))
    await _commit(session)
    return await _profile(session, updated)


@router.post("/driver/location", response_model=DriverProfileView)
async def driver_location(
    payload: LocationInput, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    driver = await _approved_driver(session, user)
    updated = await _run(service.record_location(
        session, driver_id=driver.id, latitude=payload.latitude, longitude=payload.longitude,
        accuracy_m=payload.accuracy_m, captured_at=payload.captured_at,
    ))
    await _commit(session)
    return await _profile(session, updated)


@router.get("/driver/offers", response_model=list[DispatchOfferView])
async def driver_offers(session: DatabaseSession, user: CurrentUser) -> list[dict[str, Any]]:
    await _process_expired(session)
    driver = await _approved_driver(session, user)
    rows = await session.scalars(select(TrackingOffer).where(
        TrackingOffer.driver_id == driver.id
    ).order_by(TrackingOffer.created_at.desc()).limit(20))
    return [await _offer_view(session, offer) for offer in rows]


@router.post("/offers/{offer_id}/accept", response_model=TripView)
async def accept_offer(
    offer_id: UUID, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    driver = await _approved_driver(session, user)
    trip = await _run(service.respond_to_offer(
        session, offer_id=offer_id, driver_id=driver.id, action="accept",
    ))
    assert isinstance(trip, TrackingTrip)
    await _commit(session)
    return await _trip_view(session, trip, user.id)


@router.post("/offers/{offer_id}/decline", response_model=DispatchOfferView)
async def decline_offer(
    offer_id: UUID, session: DatabaseSession, user: CurrentUser
) -> dict[str, Any]:
    await _process_expired(session)
    driver = await _approved_driver(session, user)
    offer = await _run(service.respond_to_offer(
        session, offer_id=offer_id, driver_id=driver.id, action="decline",
    ))
    assert isinstance(offer, TrackingOffer)
    await _commit(session)
    return await _offer_view(session, offer)


@router.get("/driver/active-trip", response_model=TripView | None)
async def driver_active_trip(
    session: DatabaseSession, user: CurrentUser
) -> dict[str, Any] | None:
    await _process_expired(session)
    driver = await _approved_driver(session, user)
    trip = await session.scalar(select(TrackingTrip).where(
        TrackingTrip.driver_id == driver.id,
        TrackingTrip.status.in_(service.DRIVER_ACTIVE_TRIP_STATUSES),
    ).order_by(TrackingTrip.created_at.desc()))
    return await _trip_view(session, trip, user.id) if trip else None
