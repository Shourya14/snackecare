"""Domain services for ambulance dispatch and trip lifecycle.

These functions deliberately contain no FastAPI dependencies. Callers own the
request transaction and should commit after a successful service operation.
"""

from __future__ import annotations

import math
from datetime import datetime, timedelta, timezone
from typing import Literal
from uuid import UUID

from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.ambulance_tracking.models import DriverRegistration, TrackingOffer, TrackingTrip


ACTIVE_TRIP_STATUSES = ("requested", "offered", "assigned", "en_route", "arrived", "onboard")
DRIVER_ACTIVE_TRIP_STATUSES = ("assigned", "en_route", "arrived", "onboard")
TERMINAL_TRIP_STATUSES = ("completed", "cancelled", "no_driver")
OFFER_TTL = timedelta(seconds=45)
LOCATION_MAX_AGE = timedelta(seconds=120)
LOCATION_FUTURE_TOLERANCE = timedelta(seconds=10)
LOCATION_MIN_INTERVAL = timedelta(seconds=3)


class DispatchError(Exception):
    """Base domain error translated to an HTTP response by the routes layer."""

    status_code = 400

    def __init__(self, detail: str) -> None:
        super().__init__(detail)
        self.detail = detail


class DispatchNotFoundError(DispatchError):
    status_code = 404


class DispatchForbiddenError(DispatchError):
    status_code = 403


class DispatchConflictError(DispatchError):
    status_code = 409


class DispatchValidationError(DispatchError):
    status_code = 422


class DispatchRateLimitError(DispatchError):
    status_code = 429


def _utc_now(value: datetime | None = None) -> datetime:
    current = value or datetime.now(timezone.utc)
    if current.tzinfo is None:
        return current.replace(tzinfo=timezone.utc)
    return current.astimezone(timezone.utc)


def _as_utc(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def haversine(
    latitude_a: float,
    longitude_a: float,
    latitude_b: float,
    longitude_b: float,
) -> float:
    """Return great-circle distance in kilometres."""
    radius_km = 6371.0088
    lat_a, lat_b = math.radians(latitude_a), math.radians(latitude_b)
    delta_lat = math.radians(latitude_b - latitude_a)
    delta_lon = math.radians(longitude_b - longitude_a)
    value = (
        math.sin(delta_lat / 2) ** 2
        + math.cos(lat_a) * math.cos(lat_b) * math.sin(delta_lon / 2) ** 2
    )
    return 2 * radius_km * math.asin(math.sqrt(min(1.0, value)))


def eta_minutes(distance_km: float) -> int:
    """Estimate minutes at 30 km/h; this is not a routing result."""
    return max(1, round((distance_km / 30.0) * 60))


async def rank_candidates(
    session: AsyncSession,
    trip: TrackingTrip,
    now: datetime | None = None,
) -> list[tuple[DriverRegistration, float]]:
    """Return eligible drivers ordered by pickup distance, then registration UUID."""
    current = _utc_now(now)
    previous_offer_rows = await session.execute(
        select(TrackingOffer.driver_id).where(TrackingOffer.trip_id == trip.id)
    )
    previously_offered = set(previous_offer_rows.scalars().all())

    active_rows = await session.execute(
        select(TrackingTrip.driver_id).where(
            TrackingTrip.driver_id.is_not(None),
            TrackingTrip.status.in_(DRIVER_ACTIVE_TRIP_STATUSES),
        )
    )
    busy_driver_ids = set(active_rows.scalars().all())

    pending_rows = await session.execute(
        select(TrackingOffer.driver_id).where(TrackingOffer.status == "pending")
    )
    pending_driver_ids = set(pending_rows.scalars().all())

    result = await session.execute(
        select(DriverRegistration).where(
            DriverRegistration.hospital_id == trip.hospital_id,
            DriverRegistration.status == "approved",
            DriverRegistration.availability == "available",
            DriverRegistration.user_id != trip.patient_id,
        )
    )
    candidates: list[tuple[DriverRegistration, float]] = []
    for driver in result.scalars().all():
        captured = _as_utc(driver.location_captured_at)
        if (
            driver.id in previously_offered
            or driver.id in busy_driver_ids
            or driver.id in pending_driver_ids
            or captured is None
            or captured - current > LOCATION_FUTURE_TOLERANCE
            or current - captured >= LOCATION_MAX_AGE
            or driver.latitude is None
            or driver.longitude is None
            or trip.pickup_latitude is None
            or trip.pickup_longitude is None
        ):
            continue
        driver_latitude = driver.latitude
        driver_longitude = driver.longitude
        pickup_latitude = trip.pickup_latitude
        pickup_longitude = trip.pickup_longitude
        if (
            driver_latitude is None
            or driver_longitude is None
            or pickup_latitude is None
            or pickup_longitude is None
        ):
            continue
        distance = haversine(
            driver_latitude,
            driver_longitude,
            pickup_latitude,
            pickup_longitude,
        )
        candidates.append((driver, distance))

    candidates.sort(key=lambda item: (item[1], str(item[0].id)))
    return candidates


async def _offer_next_driver(
    session: AsyncSession,
    trip: TrackingTrip,
    now: datetime,
) -> TrackingOffer | None:
    candidates = await rank_candidates(session, trip, now)
    if not candidates:
        trip.status = "no_driver"
        trip.needs_dispatcher = True
        trip.driver_id = None
        return None

    driver, distance = candidates[0]
    prior_offer_count = await session.scalar(
        select(func.count(TrackingOffer.id)).where(TrackingOffer.trip_id == trip.id)
    )
    offer = TrackingOffer(
        trip_id=trip.id,
        driver_id=driver.id,
        hospital_id=trip.hospital_id,
        rank=int(prior_offer_count or 0) + 1,
        status="pending",
        distance_km=distance,
        expires_at=now + OFFER_TTL,
    )
    session.add(offer)
    trip.status = "offered"
    trip.needs_dispatcher = False
    await session.flush()
    return offer


async def create_trip_and_offer(
    session: AsyncSession,
    *,
    patient_id: UUID,
    hospital_id: UUID,
    pickup_latitude: float,
    pickup_longitude: float,
    now: datetime | None = None,
) -> TrackingTrip:
    """Create a patient trip and offer it to the nearest eligible hospital driver."""
    current = _utc_now(now)
    trip = TrackingTrip(
        patient_id=patient_id,
        hospital_id=hospital_id,
        pickup_latitude=pickup_latitude,
        pickup_longitude=pickup_longitude,
        status="requested",
        needs_dispatcher=False,
    )
    session.add(trip)
    try:
        await session.flush()
        await _offer_next_driver(session, trip, current)
        await session.flush()
    except IntegrityError as exc:
        await session.rollback()
        raise DispatchConflictError("An active trip or dispatch offer already exists.") from exc
    return trip


async def expire_stale_offers(
    session: AsyncSession,
    now: datetime | None = None,
) -> int:
    """Expire due offers and cascade each affected trip to its next candidate."""
    current = _utc_now(now)
    rows = await session.execute(
        select(TrackingOffer)
        .where(TrackingOffer.status == "pending", TrackingOffer.expires_at <= current)
        .order_by(TrackingOffer.id)
        .with_for_update()
    )
    due_trip_ids: set[UUID] = set()
    expired_count = 0
    for offer in rows.scalars().all():
        # Recheck after obtaining the row lock; SQLite simply executes the query.
        if offer.status != "pending" or (_as_utc(offer.expires_at) or current) > current:
            continue
        offer.status = "expired"
        offer.responded_at = current
        due_trip_ids.add(offer.trip_id)
        expired_count += 1

    # Mark every due offer expired before ranking anyone. Otherwise a driver whose
    # offer expired moments ago on another trip could be incorrectly treated as busy.
    for trip_id in sorted(due_trip_ids, key=str):
        trip_result = await session.execute(
            select(TrackingTrip)
            .where(TrackingTrip.id == trip_id)
            .with_for_update()
        )
        trip = trip_result.scalar_one_or_none()
        if trip is not None and trip.status == "offered":
            await _offer_next_driver(session, trip, current)
    await session.flush()
    return expired_count


async def respond_to_offer(
    session: AsyncSession,
    *,
    offer_id: UUID,
    driver_id: UUID,
    action: Literal["accept", "decline"],
    now: datetime | None = None,
) -> TrackingTrip | TrackingOffer:
    """Accept or decline an offer owned by the specified driver registration."""
    current = _utc_now(now)
    offer_result = await session.execute(
        select(TrackingOffer).where(TrackingOffer.id == offer_id).with_for_update()
    )
    offer = offer_result.scalar_one_or_none()
    if offer is None:
        raise DispatchNotFoundError("Dispatch offer not found.")
    if offer.driver_id != driver_id:
        raise DispatchForbiddenError("This dispatch offer belongs to another driver.")
    if offer.status != "pending":
        raise DispatchConflictError("Dispatch offer has already been resolved.")
    if (_as_utc(offer.expires_at) or current) <= current:
        raise DispatchConflictError("Dispatch offer has expired.")

    trip_result = await session.execute(
        select(TrackingTrip).where(TrackingTrip.id == offer.trip_id).with_for_update()
    )
    trip = trip_result.scalar_one_or_none()
    if trip is None:
        raise DispatchNotFoundError("Trip not found.")
    driver_result = await session.execute(
        select(DriverRegistration)
        .where(DriverRegistration.id == driver_id)
        .with_for_update()
    )
    driver = driver_result.scalar_one_or_none()
    if driver is None:
        raise DispatchNotFoundError("Driver registration not found.")
    if driver.status != "approved" or driver.availability != "available":
        raise DispatchConflictError("Driver is not approved and available.")
    if trip.status != "offered" or trip.driver_id is not None:
        raise DispatchConflictError("Trip is no longer awaiting an offer response.")

    if action == "decline":
        offer.status = "declined"
        offer.responded_at = current
        await _offer_next_driver(session, trip, current)
        await session.flush()
        return offer

    if action != "accept":
        raise DispatchValidationError("Action must be 'accept' or 'decline'.")

    # Locking the trip and driver serializes competing accepts on PostgreSQL;
    # partial unique indexes remain the final guard against concurrent writers.
    driver.availability = "busy"
    trip.driver_id = driver.id
    trip.status = "assigned"
    trip.needs_dispatcher = False
    offer.status = "accepted"
    offer.responded_at = current
    try:
        await session.flush()
    except IntegrityError as exc:
        await session.rollback()
        raise DispatchConflictError("Driver or patient already has an active trip.") from exc
    return trip


async def assign_driver(
    session: AsyncSession,
    *,
    trip_id: UUID,
    driver_id: UUID,
    now: datetime | None = None,
) -> TrackingTrip:
    """Manually assign an approved, available driver to a trip in a dispatchable state."""
    current = _utc_now(now)
    # Use the same lock order as offer acceptance/expiry: offers, trip, driver.
    # This avoids a trip<->offer deadlock when a dispatcher assigns during an accept.
    pending_offer_result = await session.execute(
        select(TrackingOffer)
        .where(
            TrackingOffer.status == "pending",
            or_(TrackingOffer.trip_id == trip_id, TrackingOffer.driver_id == driver_id),
        )
        .order_by(TrackingOffer.id)
        .with_for_update()
    )
    pending_offers = list(pending_offer_result.scalars().all())

    trip_result = await session.execute(
        select(TrackingTrip).where(TrackingTrip.id == trip_id).with_for_update()
    )
    trip = trip_result.scalar_one_or_none()
    if trip is None:
        raise DispatchNotFoundError("Trip not found.")
    if trip.status not in {"requested", "offered", "no_driver"}:
        raise DispatchConflictError("Trip is not available for manual assignment.")

    driver_result = await session.execute(
        select(DriverRegistration)
        .where(DriverRegistration.id == driver_id)
        .with_for_update()
    )
    driver = driver_result.scalar_one_or_none()
    if driver is None:
        raise DispatchNotFoundError("Driver registration not found.")
    if (
        driver.status != "approved"
        or driver.availability != "available"
        or driver.hospital_id != trip.hospital_id
        or driver.user_id == trip.patient_id
    ):
        raise DispatchConflictError("Driver is not approved and available for this hospital.")

    active_result = await session.execute(
        select(TrackingTrip.id).where(
            TrackingTrip.driver_id == driver.id,
            TrackingTrip.status.in_(DRIVER_ACTIVE_TRIP_STATUSES),
        )
    )
    if active_result.scalar_one_or_none() is not None:
        raise DispatchConflictError("Driver already has an active trip.")

    for pending_offer in pending_offers:
        pending_offer.status = "superseded"
        pending_offer.responded_at = current

    driver.availability = "busy"
    trip.driver_id = driver.id
    trip.status = "assigned"
    trip.needs_dispatcher = False
    trip.updated_at = current
    try:
        await session.flush()
    except IntegrityError as exc:
        await session.rollback()
        raise DispatchConflictError("Driver or patient already has an active trip.") from exc
    return trip


async def transition_status(
    session: AsyncSession,
    *,
    trip_id: UUID,
    new_status: str,
    actor_user_id: UUID,
    actor_role: str,
    cancellation_reason: str | None = None,
    now: datetime | None = None,
) -> TrackingTrip:
    """Validate and apply a state-machine transition for an authorized actor."""
    if cancellation_reason is not None and len(cancellation_reason) > 250:
        raise DispatchValidationError("Cancellation reason must be 250 characters or fewer.")
    current = _utc_now(now)
    await session.execute(
        select(TrackingOffer)
        .where(TrackingOffer.trip_id == trip_id, TrackingOffer.status == "pending")
        .order_by(TrackingOffer.id)
        .with_for_update()
    )
    trip_result = await session.execute(
        select(TrackingTrip).where(TrackingTrip.id == trip_id).with_for_update()
    )
    trip = trip_result.scalar_one_or_none()
    if trip is None:
        raise DispatchNotFoundError("Trip not found.")

    driver: DriverRegistration | None = None
    if trip.driver_id is not None:
        driver_result = await session.execute(
            select(DriverRegistration)
            .where(DriverRegistration.id == trip.driver_id)
            .with_for_update()
        )
        driver = driver_result.scalar_one_or_none()

    if new_status == "cancelled":
        allowed_manager_roles = {"hospital_admin", "government_admin", "ambulance_dispatcher"}
        patient_owner = actor_role == "patient" and trip.patient_id == actor_user_id
        manager = actor_role in allowed_manager_roles
        if not patient_owner and not manager:
            raise DispatchForbiddenError("Not allowed to cancel this trip.")
        if trip.status not in {
            "requested", "offered", "assigned", "en_route", "arrived", "no_driver"
        }:
            raise DispatchConflictError("Trip cannot be cancelled from its current status.")
        await _supersede_pending_offers(session, trip.id, current)
        trip.status = "cancelled"
        trip.cancellation_reason = cancellation_reason
        trip.needs_dispatcher = False
        _clear_trip_location(trip)
        if driver is not None:
            driver.availability = "available"
        await session.flush()
        return trip

    if actor_role != "ambulance_crew" or driver is None or driver.user_id != actor_user_id:
        raise DispatchForbiddenError("Only the assigned driver may update trip status.")
    if driver.status != "approved":
        raise DispatchForbiddenError("Driver registration is not approved.")

    allowed: dict[str, set[str]] = {
        "assigned": {"en_route", "onboard"},
        "en_route": {"arrived", "onboard"},
        "arrived": {"onboard"},
        "onboard": {"completed"},
    }
    if new_status not in allowed.get(trip.status, set()):
        raise DispatchConflictError("Invalid trip status transition.")
    trip.status = new_status
    if new_status == "completed":
        _clear_trip_location(trip)
        driver.availability = "available"
    trip.updated_at = current
    await session.flush()
    return trip


async def _supersede_pending_offers(
    session: AsyncSession,
    trip_id: UUID,
    now: datetime,
) -> None:
    rows = await session.execute(
        select(TrackingOffer)
        .where(TrackingOffer.trip_id == trip_id, TrackingOffer.status == "pending")
        .with_for_update()
    )
    for offer in rows.scalars().all():
        offer.status = "superseded"
        offer.responded_at = now


def _clear_trip_location(trip: TrackingTrip) -> None:
    trip.latitude = None
    trip.longitude = None
    trip.accuracy_m = None
    trip.captured_at = None
    trip.received_at = None


async def set_availability(
    session: AsyncSession,
    *,
    driver_id: UUID,
    availability: Literal["offline", "available"],
) -> DriverRegistration:
    """Set an approved driver's availability; busy is managed by trip lifecycle."""
    result = await session.execute(
        select(DriverRegistration).where(DriverRegistration.id == driver_id).with_for_update()
    )
    driver = result.scalar_one_or_none()
    if driver is None:
        raise DispatchNotFoundError("Driver registration not found.")
    if driver.status != "approved":
        raise DispatchForbiddenError("Driver registration is not approved.")
    if availability not in {"offline", "available"}:
        raise DispatchValidationError("Availability must be 'offline' or 'available'.")
    active_result = await session.execute(
        select(TrackingTrip.id).where(
            TrackingTrip.driver_id == driver.id,
            TrackingTrip.status.in_(DRIVER_ACTIVE_TRIP_STATUSES),
        )
    )
    if active_result.scalar_one_or_none() is not None:
        raise DispatchConflictError("Availability cannot change while an active trip is assigned.")
    driver.availability = availability
    await session.flush()
    return driver


async def record_location(
    session: AsyncSession,
    *,
    driver_id: UUID,
    latitude: float,
    longitude: float,
    accuracy_m: float,
    captured_at: datetime,
    now: datetime | None = None,
) -> DriverRegistration:
    """Validate and store a fresh driver fix, mirroring it to an active trip."""
    current = _utc_now(now)
    captured = _utc_now(captured_at)
    age = current - captured
    if age < -LOCATION_FUTURE_TOLERANCE or age > LOCATION_MAX_AGE:
        raise DispatchValidationError("Location timestamp is stale or too far in the future.")
    if not all(math.isfinite(value) for value in (latitude, longitude, accuracy_m)):
        raise DispatchValidationError("Location values must be finite numbers.")
    if not (-90 <= latitude <= 90 and -180 <= longitude <= 180):
        raise DispatchValidationError("Latitude or longitude is outside valid bounds.")
    if accuracy_m < 0:
        raise DispatchValidationError("Location accuracy must be non-negative.")

    active_result = await session.execute(
        select(TrackingTrip)
        .where(
            TrackingTrip.driver_id == driver_id,
            TrackingTrip.status.in_(DRIVER_ACTIVE_TRIP_STATUSES),
        )
        .with_for_update()
    )
    trip = active_result.scalar_one_or_none()

    result = await session.execute(
        select(DriverRegistration).where(DriverRegistration.id == driver_id).with_for_update()
    )
    driver = result.scalar_one_or_none()
    if driver is None:
        raise DispatchNotFoundError("Driver registration not found.")
    if driver.status != "approved":
        raise DispatchForbiddenError("Driver registration is not approved.")

    previous_received = _as_utc(driver.location_received_at)
    if previous_received is not None and current - previous_received < LOCATION_MIN_INTERVAL:
        raise DispatchRateLimitError("Location updates must be at least 3 seconds apart.")

    previous_captured = _as_utc(driver.location_captured_at)
    if previous_captured is not None and captured < previous_captured:
        raise DispatchValidationError("Location timestamp must not move backwards.")

    driver.latitude = latitude
    driver.longitude = longitude
    driver.accuracy_m = accuracy_m
    driver.location_captured_at = captured
    driver.location_received_at = current
    driver.updated_at = current

    if trip is not None and trip.driver_id == driver.id and trip.status in DRIVER_ACTIVE_TRIP_STATUSES:
        trip.latitude = latitude
        trip.longitude = longitude
        trip.accuracy_m = accuracy_m
        trip.captured_at = captured
        trip.received_at = current
        trip.updated_at = current
    await session.flush()
    return driver
