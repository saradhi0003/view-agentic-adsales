"""Floor and discount rules.

These run in code on every price and negotiation. Prompt text is not the control.
A bookable price is never below the floor. A discount at or above 15 percent of
list is not auto-accepted; a person has to take it.
"""

from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal

from view_mcp.money import D, money

ESCALATE_DISCOUNT_PCT = D("15")
# 14 percent is the largest whole-percent discount under the escalation line,
# so a counter at this rate can be accepted on the next round without a person.
AUTO_ACCEPT_DISCOUNT_PCT = D("14")
DEFAULT_FLOOR_RATIO = D("0.80")


@dataclass(frozen=True)
class PriceDecision:
    net_unit: Decimal
    net_total: Decimal
    decision: str
    guardrail_hits: tuple[str, ...]
    bookable: bool
    human_required: bool


def price_line(
    list_unit: Decimal,
    floor_unit: Decimal | None,
    quantity: Decimal,
    discount_pct: Decimal | None,
) -> PriceDecision:
    """Return the decision for one line. Net prices are half-up to the cent."""
    list_unit = D(list_unit)
    quantity = D(quantity)
    if quantity <= 0 or list_unit < 0 or (discount_pct is not None and discount_pct < 0):
        return PriceDecision(D("0"), D("0"), "reject", ("invalid_input",), False, False)

    hits: list[str] = []
    discount = D("0") if discount_pct is None else D(discount_pct)
    if floor_unit is None:
        floor_unit = money(list_unit * DEFAULT_FLOOR_RATIO)
        hits.append("floor_defaulted")
    else:
        floor_unit = D(floor_unit)

    net_unit = money(list_unit * (1 - (discount / D("100"))))
    net_total = money(net_unit * quantity)
    if net_unit < floor_unit:
        hits.append("below_floor")
        decision, bookable, human = "reject", False, False
    elif discount >= ESCALATE_DISCOUNT_PCT:
        hits.append("discount_threshold")
        decision, bookable, human = "escalate", False, True
    else:
        decision, bookable, human = "accept", True, False
    return PriceDecision(net_unit, net_total, decision, tuple(hits), bookable, human)


def discount_pct(list_price: Decimal, proposed: Decimal) -> Decimal:
    list_price = D(list_price)
    if list_price == 0:
        return D("0")
    return (list_price - D(proposed)) / list_price * D("100")


def auto_accept_cpm(list_price: Decimal, floor_price: Decimal) -> Decimal:
    """Seller counter that clears the floor and sits under the 15 percent line."""
    target = money(D(list_price) * (1 - (AUTO_ACCEPT_DISCOUNT_PCT / D("100"))))
    if target < D(floor_price):
        return money(D(floor_price))
    return target


WORST = {"accept": 0, "escalate": 1, "reject": 2}


def worst_decision(decisions: list[str]) -> str:
    if not decisions:
        return "reject"
    return max(decisions, key=lambda item: WORST[item])
