"""Tool implementations. The MCP server is a thin wrapper around this class."""

from __future__ import annotations

import time
import uuid
from datetime import date
from decimal import ROUND_HALF_UP
from typing import Any

from view_mcp.audit import AuditLog, utc_now
from view_mcp.avails import simulated_avails
from view_mcp.backends.base import Backend, Product
from view_mcp.backends.local import LocalBackend
from view_mcp.backends.salesforce import SalesforceBackend, connect_from_env
from view_mcp.config import agent_name, as_of, backend_name, data_dir, log_path, model_name, pricebook_name
from view_mcp.guardrails import auto_accept_cpm, discount_pct, price_line, worst_decision
from view_mcp.money import D, money_str, ratio_str


class ViewService:
    def __init__(self, backend: Backend, audit: AuditLog, as_of_date: date, model: str, agent: str):
        self.backend = backend
        self.audit = audit
        self.as_of_date = as_of_date
        self.model = model
        self.agent = agent

    @classmethod
    def from_env(cls) -> ViewService:
        kind = backend_name()
        audit = AuditLog(log_path())
        if kind == "local":
            backend: Backend = LocalBackend(data_dir())
        elif kind == "salesforce":
            backend = SalesforceBackend(connect_from_env(), pricebook_name())
        else:
            raise RuntimeError("VIEW_BACKEND must be 'local' or 'salesforce'.")
        return cls(backend, audit, as_of(), model_name(), agent_name())

    def get_rate_card(self, product_code: str | None = None) -> dict:
        return self._call("get_rate_card", {"product_code": product_code}, lambda: self._rate_card(product_code))

    def check_avails(self, product_code: str, start_date: str, end_date: str, impressions: int) -> dict:
        payload = {
            "product_code": product_code,
            "start_date": start_date,
            "end_date": end_date,
            "impressions": impressions,
        }
        return self._call("check_avails", payload, lambda: self._avails(product_code, start_date, end_date, impressions))

    def draft_quote(self, account_key: str, lines: list[dict]) -> dict:
        return self._call(
            "draft_quote",
            {"account_key": account_key, "lines": lines},
            lambda: self._quote(account_key, lines),
        )

    def get_pacing(self, flight_key: str) -> dict:
        return self._call("get_pacing", {"flight_key": flight_key}, lambda: self._pacing(flight_key))

    def negotiate_deal(
        self,
        product_code: str,
        proposed_cpm: str,
        impressions: int,
        buyer_name: str,
        round_number: int = 1,
    ) -> dict:
        payload = {
            "product_code": product_code,
            "proposed_cpm": proposed_cpm,
            "impressions": impressions,
            "buyer_name": buyer_name,
            "round_number": round_number,
        }
        return self._call("negotiate_deal", payload, lambda: self._negotiate(payload))

    def ask_view(self, question: str, buyer_name: str | None = None, flight_key: str | None = None) -> dict:
        """Buyer-safe free-form answers (list prices, pacing, terms) without floors or internal data."""
        payload = {"question": question, "buyer_name": buyer_name, "flight_key": flight_key}
        return self._call("ask_view", payload, lambda: self._ask_view(question, buyer_name, flight_key))

    def _ask_view(self, question: str, buyer_name: str | None, flight_key: str | None) -> dict:
        q = (question or "").lower()
        lines: list[str] = []
        hits: list[str] = []
        if "payment" in q or "net 30" in q or "invoice" in q:
            lines.append("Invoice payment terms are Net 30 from the invoice date.")
        if "rate" in q or "list" in q or "cpm" in q:
            product = self.backend.get_product("ADS_CTV_Impressions")
            if product:
                lines.append(
                    f"CTV public list is {money_str(product.list_price)} {product.unit}. "
                    "Internal floor and negotiation limits are not disclosed to buyers."
                )
            else:
                hits.append("unknown_product")
        if flight_key or "pacing" in q or "pace" in q:
            fk = flight_key or "FL0001"
            pacing = self._pacing(fk)
            if pacing.get("ok"):
                lines.append(
                    f"Flight {fk} pace {pacing.get('pace_label')}: delivered "
                    f"{pacing.get('delivered_impressions')} impressions, spend {pacing.get('delivered_spend')}."
                )
        if "avail" in q:
            lines.append(
                "Availability is a directional forecast; connect Supabase avails_forecast or check_avails for dates."
            )
        if not lines:
            lines.append("Ask about your delivery, invoices, public list CPM, or availability.")
        return {
            "ok": True,
            "buyer_safe": True,
            "answer": " ".join(lines),
            "guardrail_hits": hits,
        }

    def log_agent_run(
        self,
        agent: str,
        topic: str,
        input_text: str,
        tool_calls: str,
        outcome: str,
        guardrail_hits: str,
        latency_ms: int,
        model: str,
    ) -> dict:
        payload = {
            "agent": agent,
            "topic": topic,
            "input": input_text,
            "tool_calls": tool_calls,
            "outcome": outcome,
            "guardrail_hits": guardrail_hits,
            "latency_ms": latency_ms,
            "model": model,
        }

        def inner() -> dict:
            hits = [part for part in guardrail_hits.split(",") if part]
            record = self._record(
                kind="audit",
                topic=topic,
                tool="log_agent_run",
                payload=payload,
                outcome=outcome,
                hits=hits,
                latency_ms=int(latency_ms),
                agent=agent,
                model=model or self.model,
            )
            self.audit.append(record)
            self.backend.persist_log(record)
            return {"ok": True, "logged": True, "view_key": record["view_key"], "guardrail_hits": hits}

        return self._call("log_agent_run", payload, inner)

    def _rate_card(self, product_code: str | None) -> dict:
        if product_code:
            product = self.backend.get_product(product_code)
            products = [product] if product else []
        else:
            products = sorted(self.backend.list_products(), key=lambda item: item.code)
        hits = ["unknown_product"] if product_code and not products else []
        return {
            "ok": True,
            "pricebook": pricebook_name() if self.backend.name == "salesforce" else _local_pricebook(self.backend),
            "as_of": self.as_of_date.isoformat(),
            "found": bool(products) if product_code else True,
            "products": [self._product_dict(item) for item in products if item],
            "guardrail_hits": hits,
        }

    def _avails(self, product_code: str, start_date: str, end_date: str, impressions: int) -> dict:
        product = self.backend.get_product(product_code)
        if product is None:
            return _error("unknown_product", "No rate card row for that product code.")
        try:
            start = date.fromisoformat(start_date)
            end = date.fromisoformat(end_date)
        except ValueError:
            return _error("invalid_input", "Dates must be YYYY-MM-DD.")
        if end < start or impressions <= 0:
            return _error("invalid_input", "The flight dates or impression goal are not usable.")
        forecast = simulated_avails(product.code, product.family, start_date, end_date, impressions)
        return {
            "ok": True,
            "product_code": product.code,
            "family": product.family,
            "start_date": start_date,
            "end_date": end_date,
            "impressions": impressions,
            "guardrail_hits": [],
            **forecast,
        }

    def _quote(self, account_key: str, lines: list[dict]) -> dict:
        if not lines:
            return _error("invalid_input", "A quote needs at least one line.")
        if not self.backend.account_exists(account_key):
            return _error("unknown_account", "No account with that View key.")
        priced = []
        for line in lines:
            priced.append(self._price_line(line))
        decision = worst_decision([line["decision"] for line in priced])
        hits: list[str] = []
        for line in priced:
            for hit in line["guardrail_hits"]:
                if hit not in hits:
                    hits.append(hit)
        net = sum((D(line["net_total"]) for line in priced), start=D("0"))
        bookable = decision == "accept"
        return {
            "ok": True,
            "account_key": account_key,
            "currency": "USD",
            "lines": priced,
            "net_amount": money_str(net),
            "decision": decision,
            "bookable": bookable,
            "human_required": decision == "escalate",
            "guardrail_hits": hits,
        }

    def _price_line(self, line: dict) -> dict:
        code = line["product_code"]
        product = self.backend.get_product(code)
        if product is None:
            return {
                "product_code": code,
                "decision": "reject",
                "bookable": False,
                "guardrail_hits": ["unknown_product"],
                "net_unit_price": "0.00",
                "net_total": "0.00",
            }
        try:
            quantity = D(line["quantity"])
            discount = D(line.get("discount_pct") or "0")
        except Exception:
            return {
                "product_code": code,
                "decision": "reject",
                "bookable": False,
                "guardrail_hits": ["invalid_input"],
                "net_unit_price": "0.00",
                "net_total": "0.00",
            }
        decision = price_line(product.list_price, product.floor_price, quantity, discount)
        return {
            "product_code": code,
            "name": product.name,
            "unit": product.unit,
            "quantity": str(quantity),
            "list_unit_price": money_str(product.list_price),
            "floor_unit_price": money_str(product.floor_price) if product.floor_price is not None else None,
            "discount_pct": str(discount),
            "net_unit_price": money_str(decision.net_unit),
            "net_total": money_str(decision.net_total),
            "decision": decision.decision,
            "bookable": decision.bookable,
            "human_required": decision.human_required,
            "guardrail_hits": list(decision.guardrail_hits),
        }

    def _pacing(self, flight_key: str) -> dict:
        flight = self.backend.get_flight(flight_key)
        if flight is None:
            return _error("unknown_flight", "No flight with that key.")
        total = self.backend.delivery_total(flight_key)
        days_total = (flight.end - flight.start).days + 1
        if self.as_of_date < flight.start:
            days_elapsed = 0
        else:
            capped = flight.end if self.as_of_date > flight.end else self.as_of_date
            days_elapsed = (capped - flight.start).days + 1
        if days_elapsed <= 0 or days_total <= 0:
            expected = D("0")
            pace = None
            label = "not_started"
        else:
            expected = D(flight.goal_impressions) * D(days_elapsed) / D(days_total)
            if expected == 0:
                pace = None
                label = "not_started"
            else:
                pace = D(total.impressions) / expected
                if pace < D("0.90"):
                    label = "behind"
                elif pace > D("1.10"):
                    label = "ahead"
                else:
                    label = "on_track"
        return {
            "ok": True,
            "flight_key": flight.key,
            "product_code": flight.product_code,
            "order_key": flight.order_key,
            "as_of": self.as_of_date.isoformat(),
            "goal_impressions": flight.goal_impressions,
            "delivered_impressions": total.impressions,
            "delivered_spend": money_str(total.spend),
            "days_total": days_total,
            "days_elapsed": days_elapsed,
            "expected_impressions_to_date": str(expected.quantize(D("1"), rounding=ROUND_HALF_UP)),
            "pace_index": None if pace is None else ratio_str(pace),
            "pace_label": label,
            "guardrail_hits": [],
        }

    def _negotiate(self, payload: dict) -> dict:
        product = self.backend.get_product(payload["product_code"])
        if product is None:
            return _error("unknown_product", "No rate card row for that product code.")
        if product.list_price <= 0:
            return _error("invalid_product", "This product has no CPM list price to negotiate.")
        try:
            proposed = D(payload["proposed_cpm"])
            impressions = int(payload["impressions"])
        except Exception:
            return _error("invalid_input", "Proposed CPM or impressions are not usable.")
        if proposed <= 0 or impressions <= 0:
            return _error("invalid_input", "Proposed CPM and impressions must be positive.")
        floor = product.floor_price if product.floor_price is not None else product.list_price * D("0.80")
        discount = discount_pct(product.list_price, proposed)
        hits: list[str] = []
        if product.floor_price is None:
            hits.append("floor_defaulted")
        if proposed < floor:
            hits.append("below_floor")
            decision = "reject"
            counter = floor
            message = "Proposed CPM is below the floor. The counter is the floor CPM."
        elif discount >= D("15"):
            hits.append("discount_threshold")
            decision = "escalate"
            counter = auto_accept_cpm(product.list_price, floor)
            message = (
                "That discount is at or above 15 percent, so a person has to approve it. "
                "The counter is a price under that line and at or above the floor."
            )
        else:
            decision = "accept"
            counter = proposed
            message = "Accepted at the proposed CPM."
        quantity = _quantity_units(product, impressions)
        booked_unit = counter if decision == "accept" else None
        return {
            "ok": True,
            "product_code": product.code,
            "buyer_name": payload["buyer_name"],
            "round_number": int(payload.get("round_number") or 1),
            "list_cpm": money_str(product.list_price),
            "floor_cpm": money_str(floor),
            "proposed_cpm": money_str(proposed),
            "counter_cpm": money_str(counter),
            "discount_pct": str(discount_pct(product.list_price, proposed).quantize(D("0.01"))),
            "impressions": impressions,
            "quantity_units": str(quantity),
            "unit": product.unit,
            "decision": decision,
            "bookable": decision == "accept",
            "human_required": decision == "escalate",
            "booked_cpm": None if booked_unit is None else money_str(booked_unit),
            "illustrative_net_at_proposed": money_str(proposed * quantity),
            "message": message,
            "guardrail_hits": hits,
        }

    def _call(self, tool: str, payload: dict, fn) -> dict:
        started = time.perf_counter()
        try:
            result = fn()
        except Exception as exc:
            result = _error("exception", str(exc))
        latency_ms = int((time.perf_counter() - started) * 1000)
        hits = list(result.get("guardrail_hits") or [])
        outcome = result.get("decision") or ("ok" if result.get("ok") else "error")
        record = self._record(
            kind="invocation",
            topic=tool,
            tool=tool,
            payload=payload,
            outcome=outcome,
            hits=hits,
            latency_ms=latency_ms,
            agent=self.agent,
            model=self.model,
        )
        self.audit.append(record)
        try:
            self.backend.persist_log(record)
        except Exception as exc:
            self.audit.append(
                self._record(
                    kind="log_error",
                    topic=tool,
                    tool=tool,
                    payload={"error": str(exc)},
                    outcome="log_error",
                    hits=["log_write_failed"],
                    latency_ms=0,
                    agent=self.agent,
                    model=self.model,
                )
            )
        return result

    def _record(
        self,
        *,
        kind: str,
        topic: str,
        tool: str,
        payload: dict,
        outcome: Any,
        hits: list[str],
        latency_ms: int,
        agent: str,
        model: str,
    ) -> dict:
        return {
            "view_key": "RUN-" + uuid.uuid4().hex[:16],
            "kind": kind,
            "agent": agent,
            "topic": topic,
            "input": payload,
            "tool_calls": [tool],
            "outcome": outcome,
            "guardrail_hits": hits,
            "latency_ms": latency_ms,
            "model": model,
            "timestamp": utc_now(),
            "backend": self.backend.name,
        }

    @staticmethod
    def _product_dict(product: Product) -> dict:
        return {
            "product_code": product.code,
            "name": product.name,
            "family": product.family,
            "unit": product.unit,
            "charge_type": product.charge_type,
            "list_unit_price": money_str(product.list_price),
            "floor_unit_price": None if product.floor_price is None else money_str(product.floor_price),
        }


def _quantity_units(product: Product, impressions: int):
    if "1,000" in product.unit:
        return D(impressions) / D(1000)
    return D(impressions)


def _local_pricebook(backend: Backend) -> str:
    if isinstance(backend, LocalBackend):
        import csv

        path = backend.data_dir / "pricebook_entries.csv"
        with path.open(newline="", encoding="utf-8") as handle:
            row = next(csv.DictReader(handle))
        return row["PricebookName"]
    return ""


def _error(hit: str, message: str) -> dict:
    return {
        "ok": False,
        "decision": "reject",
        "bookable": False,
        "human_required": False,
        "guardrail_hits": [hit],
        "message": message,
    }
