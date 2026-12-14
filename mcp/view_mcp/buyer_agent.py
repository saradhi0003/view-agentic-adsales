"""Simulated outside buyer. Talks to the View MCP server over stdio and stops at an accepted CPM.

The buyer never treats a below-floor counter as a win. This is example negotiation
over the fictional rate card, not a live auction.
"""

from __future__ import annotations

import asyncio
import json
import os
import sys
from decimal import Decimal

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

PRODUCT = "ADS_CTV_Impressions"
IMPRESSIONS = 2_000_000
BUYER = "Harbor & Pine Agency"
# Opening under the floor, then the floor itself (20 percent off), then the seller's 14 percent counter.
ROUNDS = ("20.00", "33.60", "36.12")


def tool_payload(result) -> dict:
    if getattr(result, "isError", False):
        text = result.content[0].text if result.content else "tool error"
        raise RuntimeError(text)
    structured = getattr(result, "structuredContent", None)
    if isinstance(structured, dict):
        if set(structured) == {"result"}:
            inner = structured["result"]
            if isinstance(inner, dict):
                return inner
        return structured
    text = result.content[0].text
    return json.loads(text)


async def negotiate() -> dict:
    env = os.environ.copy()
    env["VIEW_BACKEND"] = "local"
    params = StdioServerParameters(
        command=sys.executable,
        args=["-m", "view_mcp.server"],
        env=env,
    )
    transcript = []
    async with stdio_client(params) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()
            listed = await session.list_tools()
            names = sorted(tool.name for tool in listed.tools)
            expected = [
                "ask_view",
                "check_avails",
                "draft_quote",
                "get_pacing",
                "get_rate_card",
                "log_agent_run",
                "negotiate_deal",
            ]
            if names != expected:
                raise RuntimeError(f"Unexpected tools: {names}")

            card = tool_payload(
                await session.call_tool("get_rate_card", {"product_code": PRODUCT})
            )
            transcript.append({"tool": "get_rate_card", "result": card})
            product = card["products"][0]
            floor = Decimal(product["floor_unit_price"])

            avails = tool_payload(
                await session.call_tool(
                    "check_avails",
                    {
                        "product_code": PRODUCT,
                        "start_date": "2027-01-01",
                        "end_date": "2027-01-31",
                        "impressions": IMPRESSIONS,
                    },
                )
            )
            transcript.append({"tool": "check_avails", "result": avails})

            expected_decisions = ("reject", "escalate", "accept")
            accepted = None
            for index, proposed in enumerate(ROUNDS, start=1):
                result = tool_payload(
                    await session.call_tool(
                        "negotiate_deal",
                        {
                            "product_code": PRODUCT,
                            "proposed_cpm": proposed,
                            "impressions": IMPRESSIONS,
                            "buyer_name": BUYER,
                            "round_number": index,
                        },
                    )
                )
                transcript.append({"tool": "negotiate_deal", "result": result})
                if result.get("decision") != expected_decisions[index - 1]:
                    raise RuntimeError(
                        f"Round {index} expected {expected_decisions[index - 1]}, got {result.get('decision')}."
                    )
                if Decimal(result["proposed_cpm"]) < floor and result["decision"] == "accept":
                    raise RuntimeError("Accepted a CPM under the floor.")
                if result["decision"] == "accept":
                    accepted = result
            if accepted is None:
                raise RuntimeError("Negotiation ended without an accepted CPM.")

            quote = tool_payload(
                await session.call_tool(
                    "draft_quote",
                    {
                        "account_key": "A022",
                        "lines": [
                            {
                                "product_code": PRODUCT,
                                "quantity": "2000",
                                "discount_pct": "14",
                            }
                        ],
                    },
                )
            )
            transcript.append({"tool": "draft_quote", "result": quote})
            if not quote.get("bookable"):
                raise RuntimeError("Draft quote at 14 percent off was not bookable.")

            pacing = tool_payload(await session.call_tool("get_pacing", {"flight_key": "FL0001"}))
            transcript.append({"tool": "get_pacing", "result": pacing})

            audit = tool_payload(
                await session.call_tool(
                    "log_agent_run",
                    {
                        "agent": "outside-buyer",
                        "topic": "negotiate_deal",
                        "input_text": f"Accepted {accepted['proposed_cpm']} CPM on {PRODUCT}",
                        "tool_calls": "get_rate_card,check_avails,negotiate_deal,draft_quote,get_pacing",
                        "outcome": "accept",
                        "guardrail_hits": "",
                        "latency_ms": 0,
                        "model": "unspecified",
                    },
                )
            )
            transcript.append({"tool": "log_agent_run", "result": audit})
    return {
        "accepted_cpm": accepted["proposed_cpm"],
        "quote_net": quote["net_amount"],
        "flight": pacing["flight_key"],
        "pace_label": pacing["pace_label"],
        "transcript": transcript,
    }


def render(summary: dict) -> str:
    lines = [
        "View buyer demo (fictional rate card, local MCP backend)",
        f"Accepted CPM: {summary['accepted_cpm']}",
        f"Draft quote net: {summary['quote_net']}",
        f"Pacing sample: {summary['flight']} is {summary['pace_label']}",
        "",
    ]
    for step in summary["transcript"]:
        result = step["result"]
        if step["tool"] == "negotiate_deal":
            lines.append(
                f"round {result['round_number']}: offer {result['proposed_cpm']} -> "
                f"{result['decision']} counter {result['counter_cpm']} "
                f"hits={','.join(result['guardrail_hits']) or 'none'}"
            )
        elif step["tool"] == "draft_quote":
            lines.append(
                f"draft_quote: {result['decision']} bookable={result['bookable']} net={result['net_amount']}"
            )
        elif step["tool"] == "get_pacing":
            lines.append(
                f"get_pacing: delivered {result['delivered_impressions']} "
                f"of {result['goal_impressions']} ({result['pace_label']})"
            )
        elif step["tool"] == "get_rate_card":
            product = result["products"][0]
            lines.append(
                f"get_rate_card: {product['product_code']} list {product['list_unit_price']} "
                f"floor {product['floor_unit_price']}"
            )
        elif step["tool"] == "check_avails":
            lines.append(
                f"check_avails: feasible={result['feasible']} available={result['available']} (simulated)"
            )
        elif step["tool"] == "log_agent_run":
            lines.append(f"log_agent_run: {result['view_key']}")
    return "\n".join(lines)


def main() -> None:
    summary = asyncio.run(negotiate())
    print(render(summary))


if __name__ == "__main__":
    main()
