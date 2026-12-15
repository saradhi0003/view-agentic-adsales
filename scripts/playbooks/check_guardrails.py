#!/usr/bin/env python3
"""CI guardrail check for playbook versions (specs/replay-learn.md, step 3).

Every playbooks/<agent>/<topic>/vN.yaml must be equal or stricter than its company guardrails:
walk-away CPM at or above the rate-card floor, and max discount at or below the company max.
The guardrails come from the approved v1 of the same agent/topic, so a candidate cannot loosen
them by editing its own copy.

    python3 scripts/playbooks/check_guardrails.py            # all versions
    python3 scripts/playbooks/check_guardrails.py path.yaml  # one file
"""

from __future__ import annotations

import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
PLAYBOOKS = ROOT / "playbooks"


def baseline_for(path: Path) -> dict:
    v1 = path.parent / "v1.yaml"
    return yaml.safe_load(v1.read_text(encoding="utf-8"))["company_guardrails"]


def check(path: Path) -> list[str]:
    doc = yaml.safe_load(path.read_text(encoding="utf-8"))
    errors = []
    for field in ("version", "agent", "topic", "rules", "evidence", "status"):
        if field not in doc:
            errors.append(f"{path}: missing {field}")
    if doc.get("status") not in {"proposed", "approved", "rejected"}:
        errors.append(f"{path}: status must be proposed, approved or rejected")
    base = baseline_for(path)
    floors = base["floor_cpm"]
    max_disc = float(base["max_discount_pct"])
    own = doc.get("company_guardrails")
    if own is not None and path.name != "v1.yaml":
        for code, floor in floors.items():
            if float(own.get("floor_cpm", {}).get(code, floor)) < float(floor):
                errors.append(f"{path}: company floor for {code} lowered below {floor}")
        if float(own.get("max_discount_pct", max_disc)) > max_disc:
            errors.append(f"{path}: company max discount raised above {max_disc}")
    for style, rules in (doc.get("rules", {}).get("styles") or {}).items():
        if float(rules.get("max_discount_pct", 0)) > max_disc:
            errors.append(f"{path}: {style} max_discount_pct {rules['max_discount_pct']} > company {max_disc}")
        for code, walk in (rules.get("walk_away_cpm") or {}).items():
            if code in floors and float(walk) < float(floors[code]):
                errors.append(f"{path}: {style} walk_away_cpm {code} {walk} < floor {floors[code]}")
    return errors


def main(argv: list[str]) -> int:
    paths = [Path(a) for a in argv] or sorted(PLAYBOOKS.rglob("v*.yaml"))
    errors = [e for p in paths for e in check(p)]
    if errors:
        print("\n".join(errors))
        return 1
    print(f"Playbook guardrails OK ({len(paths)} file(s)).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
