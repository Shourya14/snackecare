import pandas as pd
from PIL import Image

from data.prepare_manifest import prepare
from data.download_inaturalist import eligible_photo


def test_image_manifest_filters_unapproved_photo_licenses() -> None:
    assert eligible_photo({"license_code": "cc-by"})
    assert eligible_photo({"license_code": "cc-by-sa"})
    assert eligible_photo({"license_code": "cc0"})
    assert not eligible_photo({"license_code": "cc-by-nc"})
    assert not eligible_photo({"license_code": None})


def test_manifest_splits_whole_observers_and_deduplicates(tmp_path) -> None:
    image_a = tmp_path / "a.png"
    image_b = tmp_path / "b.png"
    image_c = tmp_path / "c.png"
    Image.effect_noise((192, 192), 100).save(image_a)
    Image.open(image_a).save(image_b)
    Image.effect_noise((192, 192), 25).save(image_c)
    source = pd.DataFrame([
        {"image_path": str(image_a), "species": "a", "license": "cc-by", "author": "one", "source_url": "https://example.test/a", "observation_id": "1", "observer_id": "shared"},
        {"image_path": str(image_b), "species": "b", "license": "cc-by-sa", "author": "two", "source_url": "https://example.test/b", "observation_id": "2", "observer_id": "shared"},
        {"image_path": str(image_c), "species": "c", "license": "cc-by", "author": "three", "source_url": "https://example.test/c", "observation_id": "3", "observer_id": "other"},
    ])
    manifest_path = tmp_path / "source.csv"
    output_path = tmp_path / "prepared.csv"
    source.to_csv(manifest_path, index=False)
    result = prepare(manifest_path, output_path)
    assert len(result) == 2  # Identical pixels have one pHash row.
    assert result.loc[result["observer_id"] == "shared", "split"].nunique() == 1


def test_observer_split_is_stable() -> None:
    from data.prepare_manifest import _split

    assert _split("observer-7") == _split("observer-7")
