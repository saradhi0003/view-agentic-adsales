from __future__ import annotations

from pathlib import Path

import pytest

from view_mcp.audit import AuditLog
from view_mcp.backends.local import LocalBackend
from view_mcp.config import repo_root
from view_mcp.service import ViewService


@pytest.fixture
def audit(tmp_path: Path) -> AuditLog:
    return AuditLog(tmp_path / "runs.jsonl")


@pytest.fixture
def service(audit: AuditLog) -> ViewService:
    backend = LocalBackend(repo_root() / "data" / "csv")
    return ViewService(backend, audit, as_of_date=__import__("datetime").date(2026, 12, 6), model="unspecified", agent="test")


@pytest.fixture(autouse=True)
def _isolated_env(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("VIEW_BACKEND", "local")
    monkeypatch.setenv("VIEW_LOG_PATH", str(tmp_path / "stdio-runs.jsonl"))
    monkeypatch.setenv("VIEW_AS_OF", "2026-12-06")
    monkeypatch.setenv("VIEW_MODEL", "unspecified")
