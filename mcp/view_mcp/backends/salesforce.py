"""Salesforce backend. Credentials come from the environment, never from the repo.

Avails stay on the simulated forecast: CRM does not store a forecast. Rate card,
pacing, accounts, and the run log use Salesforce.
"""

from __future__ import annotations

import os
from datetime import date

from view_mcp.backends.base import DeliveryTotal, Flight, Product
from view_mcp.money import D


def soql_literal(value: str) -> str:
    return value.replace("\\", "\\\\").replace("'", "\\'")


def connect_from_env():
    """Build a simple-salesforce client. Raises RuntimeError if config is missing."""
    from simple_salesforce import Salesforce

    version = os.environ.get("SF_API_VERSION", "64.0")
    token = os.environ.get("SF_ACCESS_TOKEN", "")
    instance = os.environ.get("SF_INSTANCE_URL", "")
    if token and instance:
        return Salesforce(instance_url=instance, session_id=token, version=version)
    username = os.environ.get("SF_USERNAME", "")
    password = os.environ.get("SF_PASSWORD", "")
    security = os.environ.get("SF_SECURITY_TOKEN", "")
    missing = [
        name
        for name, present in (
            ("SF_USERNAME", username),
            ("SF_PASSWORD", password),
            ("SF_SECURITY_TOKEN", security),
        )
        if not present
    ]
    if missing:
        raise RuntimeError(
            "Salesforce backend needs SF_ACCESS_TOKEN and SF_INSTANCE_URL, "
            f"or SF_USERNAME, SF_PASSWORD, and SF_SECURITY_TOKEN. Missing: {', '.join(missing)}."
        )
    return Salesforce(
        username=username,
        password=password,
        security_token=security,
        domain=os.environ.get("SF_DOMAIN", "login"),
        version=version,
    )


class SalesforceBackend:
    name = "salesforce"

    def __init__(self, sf, pricebook_name: str):
        self.sf = sf
        self.pricebook_name = pricebook_name
        self._products: dict[str, Product] | None = None

    def list_products(self) -> list[Product]:
        return list(self._load_products().values())

    def get_product(self, code: str) -> Product | None:
        return self._load_products().get(code)

    def account_exists(self, key: str) -> bool:
        rows = self._query(
            f"SELECT Id FROM Account WHERE View_Key__c = '{soql_literal(key)}' LIMIT 1"
        )
        return bool(rows)

    def get_flight(self, key: str) -> Flight | None:
        rows = self._query(
            "SELECT View_Key__c, Product_Code__c, Start_Date__c, End_Date__c, "
            "Goal_Impressions__c, Net_CPM__c, Insertion_Order__r.View_Key__c "
            f"FROM Flight__c WHERE View_Key__c = '{soql_literal(key)}' LIMIT 1"
        )
        if not rows:
            return None
        row = rows[0]
        order = row.get("Insertion_Order__r") or {}
        return Flight(
            key=row["View_Key__c"],
            product_code=row.get("Product_Code__c") or "",
            start=date.fromisoformat(row["Start_Date__c"]),
            end=date.fromisoformat(row["End_Date__c"]),
            goal_impressions=int(row.get("Goal_Impressions__c") or 0),
            net_cpm=D(row.get("Net_CPM__c") or 0),
            order_key=(order or {}).get("View_Key__c") or "",
        )

    def delivery_total(self, flight_key: str) -> DeliveryTotal:
        rows = self._query(
            "SELECT Impressions__c, Spend__c FROM Delivery_Daily__c "
            f"WHERE Flight__r.View_Key__c = '{soql_literal(flight_key)}'"
        )
        impressions = 0
        spend = D("0")
        for row in rows:
            impressions += int(row.get("Impressions__c") or 0)
            spend += D(row.get("Spend__c") or 0)
        return DeliveryTotal(impressions, spend)

    def persist_log(self, record: dict) -> None:
        hits = record.get("guardrail_hits") or []
        if isinstance(hits, str):
            hit_text = hits
        else:
            hit_text = ",".join(hits)
        self.sf.Agent_Run_Log__c.create(
            {
                "View_Key__c": record["view_key"],
                "Agent__c": record.get("agent"),
                "Topic__c": record.get("topic"),
                "Input__c": _clip(record.get("input")),
                "Tool_Calls__c": _clip(record.get("tool_calls")),
                "Outcome__c": _clip(record.get("outcome")),
                "Guardrail_Hits__c": _clip(hit_text),
                "Latency_Ms__c": int(record.get("latency_ms") or 0),
                "Model__c": record.get("model"),
                "Backend__c": record.get("backend"),
                "Run_Timestamp__c": record.get("timestamp"),
            }
        )

    def _load_products(self) -> dict[str, Product]:
        if self._products is not None:
            return self._products
        soql = (
            "SELECT UnitPrice, Floor_Price__c, Product2.ProductCode, Product2.Name, "
            "Product2.View_Family__c, Product2.View_Unit__c, Product2.View_Charge_Type__c "
            "FROM PricebookEntry WHERE IsActive = true AND Pricebook2.Name = "
            f"'{soql_literal(self.pricebook_name)}'"
        )
        products: dict[str, Product] = {}
        for row in self._query(soql):
            product = row.get("Product2") or {}
            code = product.get("ProductCode")
            if not code:
                continue
            floor = row.get("Floor_Price__c")
            products[code] = Product(
                code=code,
                name=product.get("Name") or code,
                family=product.get("View_Family__c") or "",
                unit=product.get("View_Unit__c") or "",
                charge_type=product.get("View_Charge_Type__c") or "",
                list_price=D(row.get("UnitPrice") or 0),
                floor_price=D(floor) if floor is not None else None,
            )
        self._products = products
        return products

    def _query(self, soql: str) -> list[dict]:
        result = self.sf.query_all(soql)
        return list(result.get("records", []))


def _clip(value) -> str:
    if value is None:
        return ""
    if not isinstance(value, str):
        import json

        value = json.dumps(value, default=str)
    return value[:32000]
