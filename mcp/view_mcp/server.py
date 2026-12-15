"""stdio MCP server. Tool descriptions are for the caller; the rules live in code."""

from __future__ import annotations

import logging
import sys

from mcp.server.fastmcp import FastMCP
from pydantic import BaseModel, Field

from view_mcp.config import load_env
from view_mcp.service import ViewService


class QuoteLineInput(BaseModel):
    product_code: str
    quantity: str = Field(description="Rate card units. CPM products are priced per 1,000 impressions.")
    discount_pct: str = "0"
    start_date: str | None = None


def build_server(service: ViewService | None = None) -> FastMCP:
    load_env()
    service = service or ViewService.from_env()
    mcp = FastMCP("view")

    @mcp.tool()
    def get_rate_card(product_code: str | None = None) -> dict:
        """Return list price and floor price from the View rate card.

        Omit product_code to return the whole card. Prices are per the product's
        unit (per 1,000 impressions for CPM products). Floors are example values.
        """
        return service.get_rate_card(product_code)

    @mcp.tool()
    def check_avails(product_code: str, start_date: str, end_date: str, impressions: int) -> dict:
        """Check a simulated availability forecast for a product and flight window.

        Dates are YYYY-MM-DD. impressions is a raw impression count, not thousands.
        The local result is marked simulated. It is not a measured audience.
        """
        return service.check_avails(product_code, start_date, end_date, impressions)

    @mcp.tool()
    def draft_quote(account_key: str, lines: list[QuoteLineInput]) -> dict:
        """Draft a quote and apply the floor and discount guardrails.

        A line below the floor is rejected and is not bookable. A discount at or
        above 15 percent of list escalates to a person. Quantity is in rate-card
        units: 2000 on a CPM product is 2,000,000 impressions.
        """
        return service.draft_quote(account_key, [line.model_dump() for line in lines])

    @mcp.tool()
    def get_pacing(flight_key: str) -> dict:
        """Compare delivered impressions on a flight with the goal through the as-of date.

        pace_label is behind, on_track, ahead, or not_started. The as-of date
        defaults to 2026-12-06 so the sample delivery file stays stable.
        """
        return service.get_pacing(flight_key)

    @mcp.tool()
    def log_agent_run(
        agent: str,
        topic: str,
        input_text: str,
        tool_calls: str,
        outcome: str,
        guardrail_hits: str,
        latency_ms: int,
        model: str,
    ) -> dict:
        """Write an audit row for an agent run.

        Every tool call is already logged by the server. Use this when the caller
        wants an extra row that records the whole conversation outcome.
        """
        return service.log_agent_run(
            agent, topic, input_text, tool_calls, outcome, guardrail_hits, latency_ms, model
        )

    @mcp.tool()
    def ask_view(
        question: str,
        buyer_name: str | None = None,
        flight_key: str | None = None,
    ) -> dict:
        """Ask View a free-form buyer-safe question.

        Returns public list pricing, your flight pacing/delivery, payment terms, and
        avails guidance. Never includes floor CPM, margins, or other buyers' data.
        """
        return service.ask_view(question, buyer_name, flight_key)

    @mcp.tool()
    def negotiate_deal(
        product_code: str,
        proposed_cpm: str,
        impressions: int,
        buyer_name: str,
        round_number: int = 1,
    ) -> dict:
        """Respond to a buyer CPM offer.

        proposed_cpm is a decimal string such as "36.12", not a float.
        Offers under the floor are rejected. Offers at or above a 15 percent
        discount escalate. Nothing this tool accepts is below the floor.
        """
        return service.negotiate_deal(product_code, proposed_cpm, impressions, buyer_name, round_number)

    return mcp


def main() -> None:
    logging.basicConfig(stream=sys.stderr, level=logging.WARNING)
    build_server().run(transport="stdio")


if __name__ == "__main__":
    main()
