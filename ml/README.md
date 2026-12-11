# Snake species model and regional data

This directory contains the complete source path for a local advisory image
classifier: licensed-data acquisition, quality filtering, observer-separated
training, calibration, evaluation, TFLite export, and Flutter inference. The latest trained weights and evaluation artifacts are kept under
`artifacts/india/`; licensed source photos remain outside the repository. Metrics
are generated from the observer-separated held-out data.

## Data sources and licensing

- **Taxonomy:** obtain an authorized CSV/XLSX checklist from [The Reptile
  Database downloads](https://search.reptile-database.org/data). The pipeline
  uses accepted scientific names, higher taxonomy, India distribution text,
  and common names. It does not scrape species pages.
- **Distribution:** [GBIF](https://techdocs.gbif.org/en/openapi/v1/occurrence)
  match and occurrence APIs. Counts are evidence of reported records, not local
  abundance or proof of absence.
- **Images:** [iNaturalist API](https://www.inaturalist.org/pages/developers)
  Research Grade observations. Each image is independently checked; CC0, CC-BY,
  and CC-BY-SA are allowed. CC-BY-NC is included only for this explicitly
  non-commercial demo and must be removed before any commercial distribution.
  Missing licenses and all-rights-reserved images are rejected. The manifest
  preserves photo/observation IDs, author, source URL, and license. Follow
  current API rate guidance and retain required attribution.
- **Biology:** use [Animal Diversity Web](https://animaldiversity.org/about/)
  as a human-reviewed reference for short habitat/activity summaries. Do not
  bulk-copy text. Photos and attribution shown in regional cards must have
  separately verified reuse rights.
- **Medical significance:** `data/medical_significance.reviewed.json` is a
  WHO/GoI-based review input. It is intentionally marked as awaiting clinical
  signoff. GBIF is never used to infer medical significance.

## Build a training set

Run from this directory with Python 3.11. Linux/Colab with a GPU is recommended
for training. Native Windows uses the CPU-only `tensorflow-intel` dependency;
mobile inference remains on-device through the exported TFLite model.

```bash
python -m pip install -e '.[dev]'
mkdir -p data/source
# Place an authorized Reptile Database checklist at data/source/reptiles.csv.
python data/build_species_list.py --reptile-checklist data/source/reptiles.csv --output data/processed/species_india.csv
python data/build_hard_negative_list.py --config data/hard_negative_taxa.json --output data/processed/hard_negative_taxa.csv
python data/combine_download_targets.py --snakes data/processed/species_india.csv --negatives data/processed/hard_negative_taxa.csv --output data/processed/download_targets.csv
python data/download_inaturalist.py --species data/processed/download_targets.csv --output data/raw --max-per-species 500
python data/prepare_manifest.py --manifest data/raw/manifest.csv --output data/processed/manifest.csv
python train.py --manifest data/processed/manifest.csv --metadata data/processed/metadata.json --regions regions --output artifacts
```

Replace all example hard-negative taxa with reviewed Indian non-snake taxa and
add independently licensed images for them. The downloader labels them
`not_a_snake`; this is essential for out-of-domain abstention. Do not proceed
with placeholder taxa. Check class coverage after filtering: the observer split
must include training examples for every class and held-out examples for all
four required species. Group a class with fewer than 120 usable images or fewer
than five validation/test examples into `other_snake` instead of presenting
unsupported species claims. Do not split images from one observer across
train/validation/test. The preprocessing step filters small, dark, blurred,
duplicate, and unapproved-license images.

### India iNaturalist prototype inventory

For a reproducible India-only starter inventory, run:

```bash
python data/build_inaturalist_india_targets.py --minimum-observations 40
python data/download_inaturalist.py --species data/processed/download_targets_india.csv --output data/raw/india --place-id 6681 --max-per-species 120 --other-snake-max-per-species 10 --not-a-snake-max-per-species 20
python data/prepare_manifest.py --manifest data/raw/india/manifest.csv --output data/processed/manifest_india.csv
python data/group_sparse_species.py --manifest data/processed/manifest_india.csv --output data/processed/manifest_india_grouped.csv
python train.py --manifest data/processed/manifest_india_grouped.csv --metadata data/processed/metadata.json --output artifacts/india --regions regions
```

The inventory uses iNaturalist Research Grade observations within India (place
ID 6681) and limits images to CC0, CC-BY, CC-BY-SA, and (for this
non-commercial demo only) CC-BY-NC. It keeps the species with at least 40
qualifying observations, groups lower-frequency snake taxa as
`other_snake`, and adds a capped set of other Indian reptiles as
`not_a_snake` examples. These counts are observations, not guaranteed usable
images. The download is resumable and the per-photo manifest retains attribution
and license data. `not_a_snake` and `other_snake` are abstention labels in the
app; neither is presented as an identified species. This starter inventory is
India-wide, not a region-held-out evaluation set, and remains subject to the
same expert review and Big Four held-out recall checks as other training data.
When the available set has no eligible non-snake examples, it will not train a
`not_a_snake` class and cannot decide whether an input contains a snake. The
`other_snake` class is an abstention label for uncertain snake photos.

Training uses ImageNet-initialized MobileNetV3Small or MobileNetV3Large at 224×224, class weighting,
augmentation, two-stage fine-tuning, validation-set temperature scaling, and a
confidence-plus-margin abstain policy. Test metrics include top-1/top-3,
per-class precision/recall/F1, confusion matrix, calibration error, and the
Big Four recall. The TFLite export is checked against the Keras model before
`labels.json`, `metrics.json`, and `MODEL_CARD.md` are written. Review licenses,
class support, and errors before distributing any generated artifact.

### Current non-commercial demo run (2026-12-06)

The India acquisition was stopped at 8,171 raw images. Quality and perceptual
duplicate filtering retained 7,914 images from 1,259 observers. The observer
split was kept intact; seven sparse species with fewer than five held-out
examples were grouped into `other_snake`. The resulting classifier has 40
labels, including the four Big Four species. The source manifest contains
4,582 CC-BY-NC training photos; these weights, attribution, and demo build are
for non-commercial use only. Per-photo author, license, observation and photo
IDs, and source URLs are in `artifacts/india/training_attribution.csv`.

The deployed comparison uses MobileNetV3Large (224×224), trained from the
same filtered, observer-separated dataset and seed as the earlier Small model.
The Small baseline scored 29.5% top-1 / 48.5% top-3 and 0.049 ECE. Large scored
35.3% top-1 / 55.8% top-3 and 0.055 ECE on 620 held-out photos across 40
classes. Big Four recall: Common krait 31.3% (5/16), Russell's viper 40.0%
(2/5), Saw-scaled viper 50.0% (2/4), and Spectacled cobra 53.3% (8/15).
An ONNX Runtime center-crop replay of the same 620 test photos scored 36.8%
top-1 / 56.1% top-3 (krait 37.5%, Russell’s viper 60%, saw-scaled viper
50%, cobra 60%); this small difference from Keras reflects runtime/preprocessing
parity and should not be interpreted as a separate test set. Three-view mean-logit
inference raised top-3 to 57.4% but lowered top-1 and krait/Russell-viper recall,
so it was not deployed. Float32 TFLite and ONNX maximum absolute logit errors
against the evaluated model were 0.000024 and 0.000031. The larger model improved aggregate accuracy
and cobra recall, but remains too weak for reliable identification; the photo
screen shows the measured warning and predictions must not inform bite triage.
The collection has no non-snake examples, so the model cannot reliably reject
non-snake photos. Regional model evaluation is not available: the India-wide
test is not a region-held-out split, even though regional occurrence packs are
now bundled. Rare taxa were grouped;
classes still have uneven held-out support, and some recalls are low. The
user-facing preview must preserve these limitations. CC BY-NC material and the
resulting weights remain restricted to non-commercial demo use.

## Install the real model in mobile

Copy `artifacts/species_model.tflite`, `artifacts/species_model.onnx`, and
`artifacts/labels.json` to `mobile/assets/species/`. TFLite is used for native
mobile inference and ONNX for the web preview; both run locally after assets
load and do not upload the selected photo. The web build loads the vendored ONNX Runtime Web JavaScript and WASM files
from `mobile/web/onnxruntime/`, so inference does not depend on a runtime CDN. Android builds using `tflite_flutter`
require API 26 or newer.

## Regional identification

Regional packs are versioned JSON assets in `regions/`, validated against
`regions/schema.json`. The current bundle contains **36 state/UT packs** plus
`IN-MH-PUNE.json`. State occurrence counts come from GBIF `stateProvince`
facets; Pune uses the GBIF GADM level-2 filter `IND.20.26_1`. These counts are
records, not abundance. A species with no record is not treated as absent; the
Big Four remain visible as possible candidates. The offline selector reads
`mobile/assets/regions/index.json` and runs without a network connection.

To refresh from the already collected, license-filtered image manifest (the
builder downloads occurrence metadata only):

```bash
python data/build_india_region_packs.py --output regions
```

The builder copies compact, attributed exemplar thumbnails from the local
manifest into `mobile/assets/regions/photos/`. `CC BY-NC` photos and these
assets are restricted to non-commercial demo use. The region cards currently
mark species-specific visual details, look-alike notes, size, habitat and
activity as awaiting local expert review; they do not invent those facts.
Pune counts are district-filtered; other current packs are state-level. To add
a district, add its GBIF GADM level-2 key and display name to the builder, then
rebuild the index and packs. Medical labels remain `not_reviewed` until a
qualified WHO/GoI-based reviewer signs off. Backend routes serve
`GET /api/v1/regions` and `GET /api/v1/regions/{code}/species`; the offline
quick identifier uses bundled packs and does not send device coordinates.
### Regional photo re-ranking

For a recorded species with count `n`, the prior is
`max(0.25, 0.5 + 0.5*n/(n+20))`; an unrecorded/possible species uses `0.25`.
The four medically important species (Spectacled cobra, Common krait, Russell's
viper, Saw-scaled viper) have a universal prior floor of `0.80`. Multiply model
probability by the prior and renormalize. The calibrated model confidence and
margin are checked before applying the prior, so regional data cannot pass the
abstain threshold. If the model's top candidate is not recorded in the selected
region, the screen keeps it visible, marks it “Not commonly recorded here,” and
shows a lower-reliability note.

`train.py --regions regions` evaluates model-only versus regional top-1 accuracy
and reports Big Four recall with and without each nonempty region pack. The
evaluation uses the held-out test split, so interpret it only when that split
represents the region; inspect support and recall before release. Reduce or
remove prior weight if any Big Four recall falls. No regional evaluation result is currently reported: the India-wide held-out
split does not represent each region, and the occurrence packs are not model test sets.

### Limits and safety

Occurrence records are sparse and observer/access biased; they can lag range
changes and combine urban, agricultural, and forest observations. Record counts
are not abundance. A district-level hint cannot account for microhabitat,
season, or recent range changes. Medical labels and look-alike groups require
qualified review. Identification is advisory; keep distance, do not handle a
snake, and do not delay medical care. The offline quick identifier must end in
candidates and warnings, never a safety verdict.
