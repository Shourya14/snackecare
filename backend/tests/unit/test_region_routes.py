from app.modules.regions.routes import list_region_species, list_regions


async def test_region_catalog_is_available_without_coordinate_inputs() -> None:
    response = await list_regions()
    assert response["regions"] == [
        {"code": "IN-MH-PUNE", "name": "Pune district", "species_count": 0}
    ]


async def test_species_endpoint_returns_pack_provenance_and_question_key() -> None:
    response = await list_region_species("IN-MH-PUNE")
    assert response["region"]["district_code"] == "IN-MH-PUNE"
    assert response["species"] == []
    assert len(response["decision_questions"]) == 6
