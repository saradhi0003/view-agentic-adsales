"""Paths and environment. Existing process env wins over a .env file."""

from __future__ import annotations

import os
from datetime import date
from pathlib import Path

# En dash, matching data/csv/pricebook_entries.csv. Not a hyphen.
DEFAULT_PRICEBOOK = "AdSales Rate Card – Always-On 2026"
DEFAULT_AS_OF = "2026-12-06"


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def load_env() -> None:
    for path in (repo_root() / ".env", Path.cwd() / ".env"):
        _load_file(path)


def _load_file(path: Path) -> None:
    if not path.is_file():
        return
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        os.environ.setdefault(key, value)


def data_dir() -> Path:
    override = os.environ.get("VIEW_DATA_DIR")
    if override:
        return Path(override)
    candidates = [
        repo_root() / "data" / "csv",
        Path.cwd() / "data" / "csv",
        Path.cwd().parent / "data" / "csv",
    ]
    for candidate in candidates:
        if (candidate / "products.csv").is_file():
            return candidate
    return candidates[0]


def log_path() -> Path:
    override = os.environ.get("VIEW_LOG_PATH")
    if override:
        return Path(override)
    return repo_root() / "data" / "logs" / "agent_runs.jsonl"


def as_of() -> date:
    return date.fromisoformat(os.environ.get("VIEW_AS_OF", DEFAULT_AS_OF))


def backend_name() -> str:
    return os.environ.get("VIEW_BACKEND", "local").strip().lower()


def pricebook_name() -> str:
    return os.environ.get("VIEW_PRICEBOOK_NAME", DEFAULT_PRICEBOOK)


def model_name() -> str:
    return os.environ.get("VIEW_MODEL", "unspecified")


def agent_name() -> str:
    return os.environ.get("VIEW_AGENT_NAME", "view-mcp")
