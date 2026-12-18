#!/usr/bin/env python3
"""Tiny mock for the external contracts. Reads the saved sample responses.

    python3 external/mock_server.py --port 8765

Postman can point baseUrl at http://127.0.0.1:8765. Tests call `response_for`
directly and do not need a listening socket.
"""

from __future__ import annotations

import argparse
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
SAMPLES = ROOT / "external" / "samples"

ROUTES = {
    ("POST", "/adserver/v1/orders"): (201, "adserver/order.response.json"),
    ("POST", "/adserver/v1/lineitems"): (201, "adserver/line-item.response.json"),
    ("POST", "/adserver/v1/forecast"): (200, "adserver/forecast.response.json"),
    ("GET", "/adserver/v1/reports/delivery"): (200, "adserver/delivery.response.json"),
    ("POST", "/ssp/v1/deals"): (201, "ssp/deal.response.json"),
    ("GET", "/ssp/v1/deals/stats"): (200, "ssp/stats.response.json"),
    ("POST", "/dsp/v1/deals/accept"): (200, "dsp/accept.response.json"),
    ("GET", "/dsp/v1/bidlogs"): (200, "dsp/bidlogs.response.json"),
    ("POST", "/erp/v1/salesorders"): (201, "erp/salesorder.response.json"),
    ("GET", "/erp/v1/invoices"): (200, "erp/invoice.response.json"),
    ("POST", "/buyer/v1/proposals"): (200, "buyer/negotiation.response.json"),
    ("POST", "/buyer/v1/proposals/rounds"): (200, "buyer/negotiation.escalate.response.json"),
    ("POST", "/erp/v1/invoices"): (201, "erp/invoice.create.response.json"),
    ("GET", "/measurement/v1/campaigns/IO010/reach"): (200, "measurement/reach.response.json"),
    ("GET", "/measurement/v1/campaigns/IO010/lift"): (200, "measurement/lift.response.json"),
    ("GET", "/measurement/v1/campaigns/IO010/attribution"): (200, "measurement/attribution.response.json"),
    ("POST", "/mkt/v1/leads/score"): (200, "marketing/lead-score.response.json"),
    ("POST", "/cleanroom/v1/overlap"): (200, "cleanroom/overlap.response.json"),
}


def normalize(method: str, path: str) -> tuple[str, str]:
    path = urlparse(path).path.rstrip("/") or "/"
    if path.startswith("/adserver/v1/orders/") and path.endswith("/lineitems"):
        return method, "/adserver/v1/lineitems"
    if path.startswith("/ssp/v1/deals/") and path.endswith("/stats"):
        return method, "/ssp/v1/deals/stats"
    if "/dsp/v1/deals/" in path and path.endswith("/accept"):
        return method, "/dsp/v1/deals/accept"
    if path.startswith("/erp/v1/invoices/"):
        return method, "/erp/v1/invoices"
    if "/measurement/v1/campaigns/" in path and path.endswith("/reach"):
        return method, "/measurement/v1/campaigns/IO010/reach"
    if "/measurement/v1/campaigns/" in path and path.endswith("/lift"):
        return method, "/measurement/v1/campaigns/IO010/lift"
    if "/measurement/v1/campaigns/" in path and path.endswith("/attribution"):
        return method, "/measurement/v1/campaigns/IO010/attribution"
    if path == "/buyer/v1/proposals/rounds":
        return method, path
    if path == "/erp/v1/invoices" and method == "POST":
        return method, path
    if path.endswith("/webhooks/delivery") or path.endswith("/webhooks/deal-activated") or path.endswith("/webhooks/bid-won") or path.endswith("/webhooks/payment-applied") or path.endswith("/webhooks/negotiation"):
        return method, path
    return method, path


def response_for(method: str, path: str) -> tuple[int, dict]:
    method, key = normalize(method, path)
    if key.startswith("/") and "webhooks" in key:
        return 200, {"received": True}
    found = ROUTES.get((method, key))
    if not found:
        return 404, {"error": "no mock for " + method + " " + path}
    status, relative = found
    return status, json.loads((SAMPLES / relative).read_text(encoding="utf-8"))


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802
        self._send()

    def do_POST(self):  # noqa: N802
        length = int(self.headers.get("Content-Length", "0"))
        if length:
            self.rfile.read(length)
        self._send()

    def _send(self):
        status, body = response_for(self.command, self.path)
        payload = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, fmt, *args):
        return


def main() -> None:
    parser = argparse.ArgumentParser(description="Serve the View external-system samples")
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"View mock on http://127.0.0.1:{args.port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
