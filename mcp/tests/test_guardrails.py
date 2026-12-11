"""Decision table shared with the Apex pricing service.

Comparison is on the half-up cent price. 20.01 percent off 42.00 rounds to the
floor (33.60) and escalates. 21 percent off is 33.18 and is rejected.
"""

from decimal import Decimal

import pytest

from view_mcp.guardrails import price_line

LIST = Decimal("42")
FLOOR = Decimal("33.60")


@pytest.mark.parametrize(
    ("discount", "decision", "net_unit", "hit"),
    [
        ("0", "accept", "42.00", None),
        ("10", "accept", "37.80", None),
        ("14.99", "accept", "35.70", None),
        ("15", "escalate", "35.70", "discount_threshold"),
        ("20", "escalate", "33.60", "discount_threshold"),
        ("20.01", "escalate", "33.60", "discount_threshold"),
        ("21", "reject", "33.18", "below_floor"),
        ("25", "reject", "31.50", "below_floor"),
    ],
)
def test_floor_and_discount_table(discount, decision, net_unit, hit):
    result = price_line(LIST, FLOOR, Decimal("1000"), Decimal(discount))
    assert result.decision == decision
    assert f"{result.net_unit:.2f}" == net_unit
    assert result.net_total == (result.net_unit * Decimal("1000"))
    assert result.bookable is (decision == "accept")
    assert result.human_required is (decision == "escalate")
    if hit:
        assert hit in result.guardrail_hits
    else:
        assert result.guardrail_hits == ()


def test_custom_floor_beats_a_small_discount():
    result = price_line(Decimal("42"), Decimal("40"), Decimal("1"), Decimal("10"))
    assert result.decision == "reject"
    assert "below_floor" in result.guardrail_hits
    assert result.bookable is False


def test_missing_floor_defaults_to_eighty_percent_and_is_logged():
    result = price_line(Decimal("42"), None, Decimal("1"), Decimal("10"))
    assert result.decision == "accept"
    assert result.guardrail_hits == ("floor_defaulted",)
    assert f"{result.net_unit:.2f}" == "37.80"


def test_negative_discount_and_zero_quantity_are_rejected():
    assert price_line(LIST, FLOOR, Decimal("1"), Decimal("-1")).decision == "reject"
    assert price_line(LIST, FLOOR, Decimal("0"), Decimal("0")).guardrail_hits == ("invalid_input",)
