import json
from pathlib import Path

import pytest

from region_pack import validate_region_pack


def test_pune_pack_obeys_schema() -> None:
    root = Path(__file__).parents[1]
    payload = json.loads((root / "regions" / "IN-MH-PUNE.json").read_text(encoding="utf-8"))
    assert validate_region_pack(payload).region.district_code == "IN-MH-PUNE"


def test_invalid_question_count_is_rejected() -> None:
    with pytest.raises(ValueError):
        validate_region_pack({"schema_version": 1, "region": {}, "species": [], "look_alike_groups": [], "decision_questions": []})
