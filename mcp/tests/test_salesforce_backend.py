from datetime import date

from view_mcp.audit import AuditLog
from view_mcp.backends.salesforce import SalesforceBackend, connect_from_env
from view_mcp.service import ViewService


class _SObject:
    def __init__(self, parent, name):
        self.parent = parent
        self.name = name

    def create(self, data):
        self.parent.created.append((self.name, data))
        return {"id": "a00xx", "success": True}


class FakeSalesforce:
    def __init__(self):
        self.created = []

    def __getattr__(self, name):
        if name.startswith("__"):
            raise AttributeError(name)
        return _SObject(self, name)

    def query_all(self, soql):
        if "FROM PricebookEntry" in soql:
            return {
                "records": [
                    {
                        "UnitPrice": 42,
                        "Floor_Price__c": 33.6,
                        "Product2": {
                            "ProductCode": "ADS_CTV_Impressions",
                            "Name": "CTV Impressions (CPM)",
                            "View_Family__c": "CTV",
                            "View_Unit__c": "1,000 impressions",
                            "View_Charge_Type__c": "One-time",
                        },
                    }
                ]
            }
        if "FROM Account" in soql:
            return {"records": [{"Id": "001"}]}
        if "FROM Flight__c" in soql:
            return {
                "records": [
                    {
                        "View_Key__c": "FL0001",
                        "Product_Code__c": "ADS_CTV_Impressions",
                        "Start_Date__c": "2026-01-01",
                        "End_Date__c": "2026-01-10",
                        "Goal_Impressions__c": 1000,
                        "Net_CPM__c": 36.12,
                        "Insertion_Order__r": {"View_Key__c": "IO010"},
                    }
                ]
            }
        if "FROM Delivery_Daily__c" in soql:
            return {"records": [{"Impressions__c": 400, "Spend__c": 14.45}]}
        return {"records": []}


def test_salesforce_backend_prices_and_logs(tmp_path):
    backend = SalesforceBackend(FakeSalesforce(), "AdSales Rate Card – Always-On 2026")
    service = ViewService(
        backend,
        AuditLog(tmp_path / "runs.jsonl"),
        date(2026, 1, 5),
        "unspecified",
        "test",
    )
    card = service.get_rate_card("ADS_CTV_Impressions")
    assert card["products"][0]["floor_unit_price"] == "33.60"
    quote = service.draft_quote(
        "A022",
        [{"product_code": "ADS_CTV_Impressions", "quantity": "1000", "discount_pct": "10"}],
    )
    assert quote["bookable"] is True
    assert quote["net_amount"] == "37800.00"
    pacing = service.get_pacing("FL0001")
    assert pacing["delivered_impressions"] == 400
    assert pacing["days_elapsed"] == 5
    assert pacing["pace_label"] == "behind"
    assert pacing["expected_impressions_to_date"] == "500"
    names = [name for name, _ in backend.sf.created]
    assert names == ["Agent_Run_Log__c", "Agent_Run_Log__c", "Agent_Run_Log__c"]
    assert backend.sf.created[0][1]["Topic__c"] == "get_rate_card"
    assert backend.sf.created[0][1]["Guardrail_Hits__c"] == ""


def test_missing_salesforce_env_raises(monkeypatch):
    monkeypatch.setenv("VIEW_BACKEND", "salesforce")
    for key in ("SF_ACCESS_TOKEN", "SF_INSTANCE_URL", "SF_USERNAME", "SF_PASSWORD", "SF_SECURITY_TOKEN"):
        monkeypatch.delenv(key, raising=False)
    try:
        connect_from_env()
    except RuntimeError as exc:
        assert "SF_USERNAME" in str(exc)
    else:
        raise AssertionError("connect_from_env should fail closed without credentials")
