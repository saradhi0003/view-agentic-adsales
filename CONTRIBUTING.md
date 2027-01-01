# Contributing

This is a personal learning repository for a fictional ad-sales company. All committed data is synthetic example data.

## Setup

Python 3.11+, [uv](https://docs.astral.sh/uv/), and Node 20+.

```bash
python3 data/generate.py
cd mcp
uv sync --extra dev
uv run pytest
```

From the repo root:

```bash
make test
python3 scripts/validate_metadata.py
```

## Pull requests

1. Branch from `main`.
2. Keep money math in the existing Apex and Python actions. Do not add new money actions without an explicit owner OK.
3. Do not commit secrets, `.env` files, real Salesforce ids, or personal data.
4. Run `make test` and `python3 scripts/validate_metadata.py` before opening a pull request.
5. Describe what changed and how you tested it.

Apex tests run in a Salesforce org. GitHub Actions runs the offline pytest, connector, demo, and metadata checks.

## Code of conduct

Be precise. Do not invent metrics, demo URLs, or org results.
