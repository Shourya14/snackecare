# S5 Backend Test Report

## Added / organized test modules

- `backend/tests/unit/test_dispatch_engine.py` — dispatch distance and ETA unit coverage.
- `backend/tests/integration/test_dispatch_flow.py` — dispatch offer ranking, privacy, expiry/cascade,
  acceptance, decline/cascade, no-driver escalation, and patient trip isolation.
- `backend/tests/integration/test_doctor_workspace.py` — active access grants, non-doctor denial,
  and one-time pre-alert acknowledgement.
- `backend/tests/integration/test_tracking.py` — retained as the existing tracking regression test.

## Verification performed in the available environment

| Check | Result |
|---|---|
| `python -m compileall -q app tests` | Passed |
| Dispatch unit tests | 16 passed |
| Integration tests | Blocked during fixture setup: `aiosqlite` is not installed |
| Ruff | Not run: `ruff` is not installed |

The environment also lacks `firebase_admin` and Google authentication packages. Temporary import-only
stubs were used outside the project solely to load the test modules; they do not replace or modify the
production authentication implementation. With those imports stubbed, the unit test module ran and all
16 tests passed. Integration tests still could not start because the SQLite async driver `aiosqlite`
was unavailable. No integration test is reported as passed.

## Run locally

From `backend/`, install the declared development dependencies, then run:

```bash
python -m pip install -e ".[dev]"
python -m pytest tests/unit/test_dispatch_engine.py -q
python -m pytest tests/integration/test_dispatch_flow.py tests/integration/test_doctor_workspace.py tests/integration/test_tracking.py -q
ruff check app tests
```

`test_tracking.py` was not edited as part of S5.
