"""Add driver availability, location heartbeats, and dispatch offers."""

import sqlalchemy as sa

from alembic import op

revision = "20261211_0015"
down_revision = "20260908_0014"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "tracking_driver_registrations",
        sa.Column(
            "availability",
            sa.String(length=16),
            server_default="offline",
            nullable=False,
        ),
    )
    op.add_column(
        "tracking_driver_registrations",
        sa.Column("latitude", sa.Float(), nullable=True),
    )
    op.add_column(
        "tracking_driver_registrations",
        sa.Column("longitude", sa.Float(), nullable=True),
    )
    op.add_column(
        "tracking_driver_registrations",
        sa.Column("accuracy_m", sa.Float(), nullable=True),
    )
    op.add_column(
        "tracking_driver_registrations",
        sa.Column("location_captured_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column(
        "tracking_driver_registrations",
        sa.Column("location_received_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index(
        "ix_tracking_drivers_hospital_avail",
        "tracking_driver_registrations",
        ["hospital_id", "status", "availability"],
    )

    # no_driver is terminal for patient/driver active-trip uniqueness, but can still
    # be manually assigned by a dispatcher through the explicit assignment operation.
    op.drop_index("uq_tracking_active_patient", table_name="tracking_trips")
    op.drop_index("uq_tracking_active_driver", table_name="tracking_trips")
    op.create_index(
        "uq_tracking_active_patient",
        "tracking_trips",
        ["patient_id"],
        unique=True,
        postgresql_where=sa.text("status NOT IN ('completed','cancelled','no_driver')"),
        sqlite_where=sa.text("status NOT IN ('completed','cancelled','no_driver')"),
    )
    op.create_index(
        "uq_tracking_active_driver",
        "tracking_trips",
        ["driver_id"],
        unique=True,
        postgresql_where=sa.text(
            "status NOT IN ('completed','cancelled','no_driver') AND driver_id IS NOT NULL"
        ),
        sqlite_where=sa.text(
            "status NOT IN ('completed','cancelled','no_driver') AND driver_id IS NOT NULL"
        ),
    )

    op.add_column(
        "tracking_trips",
        sa.Column(
            "needs_dispatcher",
            sa.Boolean(),
            server_default=sa.false(),
            nullable=False,
        ),
    )
    op.add_column(
        "tracking_trips",
        sa.Column("cancellation_reason", sa.String(length=250), nullable=True),
    )

    op.add_column(
        "users",
        sa.Column(
            "affiliated_hospital_id",
            sa.Uuid(),
            sa.ForeignKey("hospital_facilities.id", ondelete="SET NULL"),
            nullable=True,
        ),
    )
    op.create_index(
        "ix_users_affiliated_hospital_id", "users", ["affiliated_hospital_id"]
    )
    op.create_check_constraint(
        "ck_users_affiliated_hospital_role",
        "users",
        "affiliated_hospital_id IS NULL OR role IN ('doctor','ambulance_dispatcher')",
    )

    op.create_table(
        "tracking_dispatch_offers",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "trip_id",
            sa.Uuid(),
            sa.ForeignKey("tracking_trips.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "driver_id",
            sa.Uuid(),
            sa.ForeignKey("tracking_driver_registrations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "hospital_id",
            sa.Uuid(),
            sa.ForeignKey("hospital_facilities.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("rank", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False, server_default="pending"),
        sa.Column("distance_km", sa.Float(), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("responded_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index(
        "ix_tracking_dispatch_offers_trip_id",
        "tracking_dispatch_offers",
        ["trip_id"],
    )
    op.create_index(
        "ix_tracking_dispatch_offers_driver_id",
        "tracking_dispatch_offers",
        ["driver_id"],
    )
    op.create_index(
        "uq_tracking_offer_pending_trip",
        "tracking_dispatch_offers",
        ["trip_id"],
        unique=True,
        postgresql_where=sa.text("status = 'pending'"),
        sqlite_where=sa.text("status = 'pending'"),
    )
    op.create_index(
        "uq_tracking_offer_pending_driver",
        "tracking_dispatch_offers",
        ["driver_id"],
        unique=True,
        postgresql_where=sa.text("status = 'pending'"),
        sqlite_where=sa.text("status = 'pending'"),
    )


def downgrade() -> None:
    op.drop_index("uq_tracking_offer_pending_driver", table_name="tracking_dispatch_offers")
    op.drop_index("uq_tracking_offer_pending_trip", table_name="tracking_dispatch_offers")
    op.drop_index("ix_tracking_dispatch_offers_driver_id", table_name="tracking_dispatch_offers")
    op.drop_index("ix_tracking_dispatch_offers_trip_id", table_name="tracking_dispatch_offers")
    op.drop_table("tracking_dispatch_offers")
    op.drop_column("tracking_trips", "cancellation_reason")
    op.drop_column("tracking_trips", "needs_dispatcher")
    op.drop_constraint("ck_users_affiliated_hospital_role", "users", type_="check")
    op.drop_index("ix_users_affiliated_hospital_id", table_name="users")
    op.drop_column("users", "affiliated_hospital_id")
    op.drop_index("uq_tracking_active_patient", table_name="tracking_trips")
    op.drop_index("uq_tracking_active_driver", table_name="tracking_trips")
    op.create_index(
        "uq_tracking_active_patient",
        "tracking_trips",
        ["patient_id"],
        unique=True,
        postgresql_where=sa.text("status NOT IN ('completed','cancelled')"),
        sqlite_where=sa.text("status NOT IN ('completed','cancelled')"),
    )
    op.create_index(
        "uq_tracking_active_driver",
        "tracking_trips",
        ["driver_id"],
        unique=True,
        postgresql_where=sa.text("status NOT IN ('completed','cancelled')"),
        sqlite_where=sa.text("status NOT IN ('completed','cancelled')"),
    )
    op.drop_index(
        "ix_tracking_drivers_hospital_avail",
        table_name="tracking_driver_registrations",
    )
    op.drop_column("tracking_driver_registrations", "location_received_at")
    op.drop_column("tracking_driver_registrations", "location_captured_at")
    op.drop_column("tracking_driver_registrations", "accuracy_m")
    op.drop_column("tracking_driver_registrations", "longitude")
    op.drop_column("tracking_driver_registrations", "latitude")
    op.drop_column("tracking_driver_registrations", "availability")
