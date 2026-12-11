"""Backend surface the tools use. Logging of the call itself is separate."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Protocol


@dataclass(frozen=True)
class Product:
    code: str
    name: str
    family: str
    unit: str
    charge_type: str
    list_price: Decimal
    floor_price: Decimal | None


@dataclass(frozen=True)
class Flight:
    key: str
    product_code: str
    start: date
    end: date
    goal_impressions: int
    net_cpm: Decimal
    order_key: str


@dataclass(frozen=True)
class DeliveryTotal:
    impressions: int
    spend: Decimal


class Backend(Protocol):
    name: str

    def list_products(self) -> list[Product]:
        ...

    def get_product(self, code: str) -> Product | None:
        ...

    def account_exists(self, key: str) -> bool:
        ...

    def get_flight(self, key: str) -> Flight | None:
        ...

    def delivery_total(self, flight_key: str) -> DeliveryTotal:
        ...

    def persist_log(self, record: dict) -> None:
        """Write the run log to the system of record. Local file logging is separate."""
