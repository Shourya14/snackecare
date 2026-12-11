import math

import pytest

from app.modules.ambulance_tracking.service import eta_minutes, haversine


def test_haversine_same_point_is_zero() -> None:
    assert haversine(18.5204, 73.8567, 18.5204, 73.8567) == pytest.approx(0.0)


def test_haversine_pune_to_mumbai_is_reasonable() -> None:
    distance = haversine(18.5204, 73.8567, 19.0760, 72.8777)
    assert 115 <= distance <= 125


def test_haversine_is_symmetric_and_finite() -> None:
    forward = haversine(18.52, 73.85, 19.07, 72.87)
    reverse = haversine(19.07, 72.87, 18.52, 73.85)
    assert math.isfinite(forward)
    assert forward == pytest.approx(reverse)


@pytest.mark.parametrize(
    ("distance_km", "expected"),
    [(0.0, 1), (0.5, 1), (1.0, 2), (15.0, 30)],
)
def test_eta_minutes_uses_30_kmh_floor(distance_km: float, expected: int) -> None:
    assert eta_minutes(distance_km) == expected

@pytest.mark.parametrize(
    ("distance_km", "expected"),
    [
        (0.01, 1),
        (0.249, 1),
        (0.25, 1),
        (0.251, 1),
        (29.9, 60),
        (30.0, 60),
        (45.0, 90),
    ],
)
def test_eta_minutes_is_a_rough_30_kmh_estimate(distance_km: float, expected: int) -> None:
    assert eta_minutes(distance_km) == expected


def test_haversine_handles_antimeridian_crossing() -> None:
    # Points one degree apart across the date line are close, not almost 360 degrees apart.
    distance = haversine(0.0, 179.5, 0.0, -179.5)
    assert distance == pytest.approx(111.2, rel=0.01)


def test_haversine_handles_near_polar_points() -> None:
    distance = haversine(89.0, 0.0, 89.0, 90.0)
    assert math.isfinite(distance)
    assert distance > 0
