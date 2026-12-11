def test_ask_view_buyer_safe_list_price(service):
    res = service.ask_view("What is your list CPM for CTV?")
    assert res["ok"]
    assert "42.00" in res["answer"]
    assert "33.60" not in res["answer"]


def test_ask_view_payment_terms(service):
    res = service.ask_view("What are invoice payment terms?")
    assert "Net 30" in res["answer"]