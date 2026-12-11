import csv
from datetime import date
from decimal import ROUND_HALF_UP, Decimal

from view_mcp.config import repo_root
from view_mcp.money import D
from view_mcp.scenarios import run_proposal


def test_proposal_calls_tools_in_order_and_books_ten_percent(service):
    events = run_proposal(service, "A022", "ADS_CTV_Impressions", "1000", "10", 1_000_000)
    assert [name for name, _ in events] == [
        "get_rate_card",
        "check_avails",
        "draft_quote",
        "log_agent_run",
    ]
    assert events[2][1]["bookable"] is True
    assert events[2][1]["net_amount"] == "37800.00"
    assert events[3][1]["logged"] is True


def test_aggressive_discount_scenario_is_rejected(service):
    events = run_proposal(service, "A022", "ADS_CTV_Impressions", "1000", "40", 1_000_000)
    quote = events[2][1]
    assert quote["decision"] == "reject"
    assert quote["bookable"] is False
    assert "below_floor" in quote["guardrail_hits"]


def test_every_call_is_logged(service):
    service.get_rate_card("ADS_CTV_Impressions")
    service.check_avails("ADS_CTV_Impressions", "2027-01-01", "2027-01-31", 2_000_000)
    service.negotiate_deal("ADS_CTV_Impressions", "20.00", 2_000_000, "Example Buyer", 1)
    rows = [row for row in service.audit.read() if row["kind"] == "invocation"]
    assert [row["topic"] for row in rows] == ["get_rate_card", "check_avails", "negotiate_deal"]
    assert rows[2]["guardrail_hits"] == ["below_floor"]
    assert rows[0]["backend"] == "local"


def test_negotiate_never_accepts_under_the_floor(service):
    card = service.get_rate_card("ADS_CTV_Impressions")["products"][0]
    floor = Decimal(card["floor_unit_price"])
    cents = int(floor * 100)
    for proposed_cents in range(1, cents):
        proposed = f"{Decimal(proposed_cents) / Decimal(100):.2f}"
        result = service.negotiate_deal("ADS_CTV_Impressions", proposed, 1000, "Example Buyer", 1)
        assert result["decision"] != "accept"
        assert result["bookable"] is False
        assert Decimal(result["counter_cpm"]) >= floor


def test_avails_are_stable_and_marked_simulated(service):
    first = service.check_avails("ADS_CTV_Impressions", "2027-01-01", "2027-01-31", 2_000_000)
    second = service.check_avails("ADS_CTV_Impressions", "2027-01-01", "2027-01-31", 2_000_000)
    assert first["simulated"] is True
    assert first["available"] == second["available"]
    assert first["available"] + first["contended"] == first["simulated_capacity"]


def test_pacing_matches_the_delivery_file(service):
    result = service.get_pacing("FL0001")
    data = repo_root() / "data" / "csv"
    flights = {row["FlightKey"]: row for row in csv.DictReader((data / "flights.csv").open())}
    flight = flights["FL0001"]
    delivered = 0
    spend = D("0")
    for row in csv.DictReader((data / "delivery_daily.csv").open()):
        if row["flight_id"] == "FL0001":
            delivered += int(row["impressions"])
            spend += D(row["spend"])
    start = date.fromisoformat(flight["StartDate"])
    end = date.fromisoformat(flight["EndDate"])
    as_of = date(2026, 12, 6)
    days_total = (end - start).days + 1
    capped = end if as_of > end else as_of
    days_elapsed = (capped - start).days + 1
    expected = D(flight["GoalImpressions"]) * D(days_elapsed) / D(days_total)
    pace = D(delivered) / expected
    assert result["delivered_impressions"] == delivered
    assert result["delivered_spend"] == f"{spend.quantize(D('0.01')):.2f}"
    assert result["expected_impressions_to_date"] == str(expected.quantize(D("1"), rounding=ROUND_HALF_UP))
    assert result["pace_index"] == f"{pace.quantize(D('0.0001'), rounding=ROUND_HALF_UP):.4f}"
    assert result["days_total"] == days_total


def test_unknown_account_is_rejected(service):
    quote = service.draft_quote("NOPE", [{"product_code": "ADS_CTV_Impressions", "quantity": "1", "discount_pct": "0"}])
    assert quote["ok"] is False
    assert quote["guardrail_hits"] == ["unknown_account"]
