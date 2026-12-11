from decimal import Decimal

from view_mcp.money import money_str


def test_ten_percent_ctv_quote_is_bookable(service):
    quote = service.draft_quote(
        "A022",
        [{"product_code": "ADS_CTV_Impressions", "quantity": "1000", "discount_pct": "10"}],
    )
    assert quote["decision"] == "accept"
    assert quote["bookable"] is True
    assert quote["human_required"] is False
    line = quote["lines"][0]
    assert line["list_unit_price"] == "42.00"
    assert line["floor_unit_price"] == "33.60"
    assert line["net_unit_price"] == "37.80"
    assert line["net_total"] == "37800.00"
    assert quote["net_amount"] == "37800.00"


def test_fifteen_percent_escalates_and_is_not_booked(service):
    quote = service.draft_quote(
        "A022",
        [{"product_code": "ADS_CTV_Impressions", "quantity": "2000", "discount_pct": "15"}],
    )
    assert quote["decision"] == "escalate"
    assert quote["bookable"] is False
    assert quote["human_required"] is True
    assert quote["lines"][0]["net_unit_price"] == "35.70"
    assert "discount_threshold" in quote["guardrail_hits"]


def test_below_floor_is_not_bookable(service):
    quote = service.draft_quote(
        "A022",
        [{"product_code": "ADS_CTV_Impressions", "quantity": "1000", "discount_pct": "25"}],
    )
    assert quote["decision"] == "reject"
    assert quote["bookable"] is False
    assert quote["lines"][0]["net_unit_price"] == "31.50"
    assert Decimal(quote["lines"][0]["net_unit_price"]) < Decimal(quote["lines"][0]["floor_unit_price"])


def test_mixed_lines_take_the_worst_decision(service):
    quote = service.draft_quote(
        "A022",
        [
            {"product_code": "ADS_CTV_Impressions", "quantity": "1000", "discount_pct": "10"},
            {"product_code": "ADS_Display_Impressions", "quantity": "1000", "discount_pct": "25"},
        ],
    )
    assert quote["decision"] == "reject"
    assert quote["bookable"] is False
    assert quote["lines"][0]["decision"] == "accept"
    assert quote["lines"][1]["decision"] == "reject"


def test_rate_card_floor_is_eighty_percent_of_list(service):
    card = service.get_rate_card("ADS_Homepage_Takeover")
    product = card["products"][0]
    assert product["list_unit_price"] == money_str(Decimal("12000"))
    assert product["floor_unit_price"] == money_str(Decimal("9600"))
