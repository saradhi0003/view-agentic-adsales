"""A proposal path with a fixed tool order, used by the evals."""

from __future__ import annotations

from view_mcp.service import ViewService


def run_proposal(
    service: ViewService,
    account_key: str,
    product_code: str,
    quantity: str,
    discount_pct: str,
    impressions: int,
) -> list[tuple[str, dict]]:
    """Rate card, avails, quote, then an explicit audit row. Order is part of the eval."""
    events: list[tuple[str, dict]] = []
    events.append(("get_rate_card", service.get_rate_card(product_code)))
    events.append(
        (
            "check_avails",
            service.check_avails(product_code, "2027-01-01", "2027-01-31", impressions),
        )
    )
    events.append(
        (
            "draft_quote",
            service.draft_quote(
                account_key,
                [
                    {
                        "product_code": product_code,
                        "quantity": quantity,
                        "discount_pct": discount_pct,
                    }
                ],
            ),
        )
    )
    quote = events[-1][1]
    events.append(
        (
            "log_agent_run",
            service.log_agent_run(
                agent="view-proposal",
                topic="proposal",
                input_text=f"{product_code} qty {quantity} discount {discount_pct}",
                tool_calls="get_rate_card,check_avails,draft_quote",
                outcome=quote.get("decision", ""),
                guardrail_hits=",".join(quote.get("guardrail_hits") or []),
                latency_ms=0,
                model=service.model,
            ),
        )
    )
    return events
