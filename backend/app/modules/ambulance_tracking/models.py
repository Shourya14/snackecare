from datetime import datetime
from uuid import UUID

from sqlalchemy import DateTime, Float, ForeignKey, Index, String, text
from sqlalchemy.orm import Mapped, mapped_column

from app.infrastructure.database.base import Base, UUIDTimestampMixin


class DriverRegistration(UUIDTimestampMixin, Base):
    __tablename__ = "tracking_driver_registrations"
    __table_args__ = (
        Index(
            "ix_tracking_drivers_hospital_avail",
            "hospital_id",
            "status",
            "availability",
        ),
    )

    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), unique=True)
    hospital_id: Mapped[UUID] = mapped_column(ForeignKey("hospital_facilities.id"), index=True)
    driver_name: Mapped[str] = mapped_column(String(120))
    vehicle_number: Mapped[str] = mapped_column(String(32))
    verification_reference: Mapped[str] = mapped_column(String(120))
    status: Mapped[str] = mapped_column(String(24), default="pending")
    reviewed_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    availability: Mapped[str] = mapped_column(
        String(16), default="offline", server_default="offline", nullable=False
    )
    latitude: Mapped[float | None] = mapped_column(Float)
    longitude: Mapped[float | None] = mapped_column(Float)
    accuracy_m: Mapped[float | None] = mapped_column(Float)
    location_captured_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    location_received_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class TrackingTrip(UUIDTimestampMixin, Base):
    __tablename__ = "tracking_trips"
    __table_args__ = (
        Index(
            "uq_tracking_active_patient",
            "patient_id",
            unique=True,
            postgresql_where=text("status NOT IN ('completed','cancelled','no_driver')"),
            sqlite_where=text("status NOT IN ('completed','cancelled','no_driver')"),
        ),
        Index(
            "uq_tracking_active_driver",
            "driver_id",
            unique=True,
            postgresql_where=text(
                "status NOT IN ('completed','cancelled','no_driver') AND driver_id IS NOT NULL"
            ),
            sqlite_where=text(
                "status NOT IN ('completed','cancelled','no_driver') AND driver_id IS NOT NULL"
            ),
        ),
    )

    patient_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), index=True)
    hospital_id: Mapped[UUID] = mapped_column(ForeignKey("hospital_facilities.id"), index=True)
    driver_id: Mapped[UUID | None] = mapped_column(ForeignKey("tracking_driver_registrations.id"))
    status: Mapped[str] = mapped_column(String(24), default="requested")
    needs_dispatcher: Mapped[bool] = mapped_column(
        default=False, server_default=text("false"), nullable=False
    )
    cancellation_reason: Mapped[str | None] = mapped_column(String(250))
    pickup_latitude: Mapped[float | None] = mapped_column(Float)
    pickup_longitude: Mapped[float | None] = mapped_column(Float)
    latitude: Mapped[float | None] = mapped_column(Float)
    longitude: Mapped[float | None] = mapped_column(Float)
    accuracy_m: Mapped[float | None] = mapped_column(Float)
    captured_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    received_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class DispatchOffer(UUIDTimestampMixin, Base):
    __tablename__ = "tracking_dispatch_offers"
    __table_args__ = (
        Index(
            "uq_tracking_offer_pending_trip",
            "trip_id",
            unique=True,
            postgresql_where=text("status = 'pending'"),
            sqlite_where=text("status = 'pending'"),
        ),
        Index(
            "uq_tracking_offer_pending_driver",
            "driver_id",
            unique=True,
            postgresql_where=text("status = 'pending'"),
            sqlite_where=text("status = 'pending'"),
        ),
        Index("ix_tracking_dispatch_offers_trip_id", "trip_id"),
        Index("ix_tracking_dispatch_offers_driver_id", "driver_id"),
    )

    trip_id: Mapped[UUID] = mapped_column(
        ForeignKey("tracking_trips.id", ondelete="CASCADE"), nullable=False
    )
    driver_id: Mapped[UUID] = mapped_column(
        ForeignKey("tracking_driver_registrations.id", ondelete="CASCADE"), nullable=False
    )
    hospital_id: Mapped[UUID] = mapped_column(
        ForeignKey("hospital_facilities.id", ondelete="CASCADE"), nullable=False
    )
    rank: Mapped[int] = mapped_column(nullable=False)
    status: Mapped[str] = mapped_column(
        String(16), default="pending", server_default="pending", nullable=False
    )
    distance_km: Mapped[float] = mapped_column(Float, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    responded_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


# Backward-compatible alias for existing route and test imports.
TrackingOffer = DispatchOffer
