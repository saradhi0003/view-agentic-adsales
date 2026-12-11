import asyncio

from view_mcp.buyer_agent import negotiate, render


def test_buyer_demo_accepts_above_the_floor():
    summary = asyncio.run(negotiate())
    assert summary["accepted_cpm"] == "36.12"
    assert summary["quote_net"] == "72240.00"
    assert summary["flight"] == "FL0001"
    decisions = [
        step["result"]["decision"]
        for step in summary["transcript"]
        if step["tool"] == "negotiate_deal"
    ]
    assert decisions == ["reject", "escalate", "accept"]
    text = render(summary)
    assert "Accepted CPM: 36.12" in text
    assert "below_floor" in text
