Training pipeline output goes here for local mobile builds:

- `species_model.tflite`
- `labels.json`

Generate these files with the commands in `../../../../ml/README.md`, then copy
the outputs from `ml/artifacts/`. Model binaries and raw images are excluded from
source control. The app shows an explicit unavailable state until both files are
installed.
