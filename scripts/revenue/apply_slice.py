#!/usr/bin/env python3
"""Print the Revenue Cloud equivalent of the Phase 1 CPQ slice.

Product Catalog Management and Salesforce Pricing Connect endpoints differ by
release. This script does not call them. It checks the mapping file and prints
the click path. Pass --execute to record that the remaining steps are manual.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAPPING = ROOT / "cpq" / "slice" / "revenue_cloud_mapping.yaml"


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description="Show the Revenue Cloud slice mapping")
    parser.add_argument("--execute", action="store_true")
    parser.parse_args(argv)
    text = MAPPING.read_text(encoding="utf-8")
    if "ADS_CTV_Impressions" not in text or "ProductRelatedComponent" not in text:
        print("Mapping file is missing the Phase 1 rows.", file=sys.stderr)
        raise SystemExit(1)
    print(text)
    print(
        "No Revenue Cloud Connect call was made. "
        "Create the product relationship, pricing procedure, and constraint rule "
        "from docs/revenue-cloud-mapping.md in the Revenue Cloud org."
    )


if __name__ == "__main__":
    main()
