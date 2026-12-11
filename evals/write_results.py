#!/usr/bin/env python3
"""Rewrite evals/results.md and the README badge from a pytest junit file."""

from __future__ import annotations

import argparse
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
README = ROOT / "README.md"
RESULTS = ROOT / "evals" / "results.md"
START = "<!-- eval-badge:start -->"
END = "<!-- eval-badge:end -->"


def load(path: Path) -> tuple[int, int, int, int, list[str]]:
    root = ET.parse(path).getroot()
    suites = [root] if root.tag == "testsuite" else list(root.iter("testsuite"))
    tests = failures = errors = skipped = 0
    names: list[str] = []
    seen = set()
    for suite in suites:
        # Nested testsuites repeat the parent totals. Count cases instead.
        for case in suite.findall("testcase"):
            name = f"{case.attrib.get('classname', '')}::{case.attrib.get('name', '')}"
            if name in seen:
                continue
            seen.add(name)
            names.append(name)
            tests += 1
            if case.find("failure") is not None:
                failures += 1
            elif case.find("error") is not None:
                errors += 1
            elif case.find("skipped") is not None:
                skipped += 1
    return tests, failures, errors, skipped, sorted(names)


def badge(passed: int, tests: int) -> str:
    rate = 0 if tests == 0 else round(100 * passed / tests)
    color = "brightgreen" if rate == 100 else "yellow" if rate >= 80 else "red"
    # Shields encodes a slash as %2F and a percent sign as %25.
    text = f"{passed}%2F{tests}_{rate}%25"
    return f"![MCP evals](https://img.shields.io/badge/mcp_evals-{text}-{color})"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--junit", default=str(ROOT / "evals" / "junit.xml"))
    args = parser.parse_args()
    tests, failures, errors, skipped, names = load(Path(args.junit))
    passed = tests - failures - errors - skipped
    rate = 0 if tests == 0 else (100 * passed / tests)
    rate_text = f"{rate:.0f}%" if rate == int(rate) else f"{rate:.1f}%"
    lines = [
        "# MCP eval results",
        "",
        "Produced by `evals/write_results.py` from the pytest junit file. Do not type the counts by hand.",
        "",
        f"- Tests: {tests}",
        f"- Passed: {passed}",
        f"- Failed: {failures}",
        f"- Errors: {errors}",
        f"- Skipped: {skipped}",
        f"- Pass rate: {rate_text}",
        "",
        "## Tests",
        "",
    ]
    lines.extend(f"- `{name}`" for name in names)
    lines.append("")
    RESULTS.write_text("\n".join(lines), encoding="utf-8")
    readme = README.read_text(encoding="utf-8")
    block = f"{START}\n{badge(passed, tests)}\n{END}"
    if START not in readme or END not in readme:
        raise SystemExit("README is missing eval badge markers")
    before, rest = readme.split(START, 1)
    _, after = rest.split(END, 1)
    README.write_text(before + block + after, encoding="utf-8")
    print(f"{passed}/{tests} passed ({rate_text})")


if __name__ == "__main__":
    main()
