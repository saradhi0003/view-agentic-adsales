"""Money helpers shared by the guardrails.

Prices are Decimal, rounded half up to the cent, which matches the Apex
pricing service. Do not switch this to Python's built-in round (half even).
"""

from __future__ import annotations

from decimal import Decimal, ROUND_HALF_UP

CENT = Decimal("0.01")
FOUR = Decimal("0.0001")


def D(value: Decimal | int | str) -> Decimal:
    return value if isinstance(value, Decimal) else Decimal(str(value))


def money(value: Decimal) -> Decimal:
    return D(value).quantize(CENT, rounding=ROUND_HALF_UP)


def money_str(value: Decimal) -> str:
    return f"{money(value):.2f}"


def ratio_str(value: Decimal) -> str:
    return f"{D(value).quantize(FOUR, rounding=ROUND_HALF_UP):.4f}"
