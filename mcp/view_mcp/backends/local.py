"""CSV backend. No Salesforce credentials, no network."""

from __future__ import annotations

import csv
from datetime import date
from pathlib import Path

from view_mcp.backends.base import DeliveryTotal, Flight, Product
from view_mcp.money import D


class LocalBackend:
    name = "local"

    def __init__(self, data_dir: Path):
        self.data_dir = data_dir
        self._products: dict[str, Product] | None = None
        self._accounts: set[str] | None = None
        self._flights: dict[str, Flight] | None = None
        self._delivery: dict[str, DeliveryTotal] | None = None

    def _rows(self, name: str) -> list[dict[str, str]]:
        path = self.data_dir / name
        with path.open(newline="", encoding="utf-8") as handle:
            return list(csv.DictReader(handle))

    def list_products(self) -> list[Product]:
        return list(self._product_map().values())

    def get_product(self, code: str) -> Product | None:
        return self._product_map().get(code)

    def account_exists(self, key: str) -> bool:
        if self._accounts is None:
            self._accounts = {row["AccountKey"] for row in self._rows("accounts.csv")}
        return key in self._accounts

    def get_flight(self, key: str) -> Flight | None:
        return self._flight_map().get(key)

    def delivery_total(self, flight_key: str) -> DeliveryTotal:
        return self._delivery_map().get(flight_key, DeliveryTotal(0, D("0")))

    def persist_log(self, record: dict) -> None:
        return None

    def _product_map(self) -> dict[str, Product]:
        if self._products is None:
            prices = {row["ProductCode"]: row for row in self._rows("pricebook_entries.csv")}
            products: dict[str, Product] = {}
            for row in self._rows("products.csv"):
                price = prices.get(row["ProductCode"])
                if price is None:
                    continue
                floor = price["FloorPrice"].strip()
                products[row["ProductCode"]] = Product(
                    code=row["ProductCode"],
                    name=row["Name"],
                    family=row["Family"],
                    unit=row["Unit"],
                    charge_type=row["ChargeType"],
                    list_price=D(price["UnitPrice"]),
                    floor_price=D(floor) if floor else None,
                )
            self._products = products
        return self._products

    def _flight_map(self) -> dict[str, Flight]:
        if self._flights is None:
            self._flights = {}
            for row in self._rows("flights.csv"):
                self._flights[row["FlightKey"]] = Flight(
                    key=row["FlightKey"],
                    product_code=row["ProductCode"],
                    start=date.fromisoformat(row["StartDate"]),
                    end=date.fromisoformat(row["EndDate"]),
                    goal_impressions=int(row["GoalImpressions"]),
                    net_cpm=D(row["NetCPM"]),
                    order_key=row["OrderKey"],
                )
        return self._flights

    def _delivery_map(self) -> dict[str, DeliveryTotal]:
        if self._delivery is None:
            totals: dict[str, list] = {}
            for row in self._rows("delivery_daily.csv"):
                bucket = totals.setdefault(row["flight_id"], [0, D("0")])
                bucket[0] += int(row["impressions"])
                bucket[1] += D(row["spend"])
            self._delivery = {
                key: DeliveryTotal(impressions, spend) for key, (impressions, spend) in totals.items()
            }
        return self._delivery
