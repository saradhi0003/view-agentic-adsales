"""Deterministic availability simulation.

The ad server mock is the system of record for a real forecast. This function
is a stand-in so the tool runs with no network. The capacity figures are
fixed simulation inputs, not measured audience numbers.
"""

from __future__ import annotations

import hashlib
from decimal import Decimal

from view_mcp.money import D

# Fixed fictional capacities for one flight window, by product family.
SIMULATED_FLIGHT_CAPACITY = {
    "CTV": 8_000_000,
    "Display": 25_000_000,
    "Video": 6_000_000,
    "Native": 4_000_000,
    "Linear": 200,
    "Sponsorship": 30,
    "Audio": 3_000_000,
    "Programmatic": 10_000_000,
    "Data Product": 50_000_000,
    "Usage": 20_000_000,
    "Services": 100,
    "Bundle": 1_000_000,
}


def simulated_avails(product_code: str, family: str, start: str, end: str, impressions: int) -> dict:
    digest = hashlib.sha256(f"{product_code}|{start}|{end}".encode()).hexdigest()
    bucket = int(digest[:8], 16)
    capacity = SIMULATED_FLIGHT_CAPACITY.get(family, 1_000_000)
    contended_pct = D(10 + (bucket % 25)) / D(100)
    contended = int(D(capacity) * contended_pct)
    available = capacity - contended
    confidence = D("0.70") + (D(bucket % 20) / D(100))
    return {
        "simulated": True,
        "simulated_capacity": capacity,
        "available": available,
        "contended": contended,
        "confidence": f"{confidence.quantize(Decimal('0.01')):.2f}",
        "feasible": impressions <= available,
        "note": "Simulated forecast for local runs. A connected ad server mock is the forecast of record.",
    }
