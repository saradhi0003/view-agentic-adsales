#!/usr/bin/env python3
"""Write JSON Schemas, samples, webhook bodies, and the Postman collection.

Re-run after editing PAYLOADS. The collection stays importable (Collection v2.1).
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_DIR = ROOT / "external" / "schemas"
SAMPLE_DIR = ROOT / "external" / "samples"
WEBHOOK_DIR = ROOT / "external" / "webhooks"
POSTMAN = ROOT / "external" / "postman" / "view_external_systems.postman_collection.json"

SCHEMA = "https://json-schema.org/draft/2020-12/schema"


def object_schema(properties: dict, required: list[str], description: str) -> dict:
    return {
        "$schema": SCHEMA,
        "type": "object",
        "additionalProperties": False,
        "description": description,
        "properties": properties,
        "required": required,
    }


def prop(kind: str, description: str, **extra) -> dict:
    data = {"type": kind, "description": description}
    data.update(extra)
    return data


# Payloads use the same keys as the generated sample rows (IO010, FL0001, ...).
ORDER_REQUEST = {
    "name": "Example order",
    "advertiserId": "ADV-5001",
    "externalOrderId": "IO010",
    "traffickerId": "U011",
    "currencyCode": "USD",
    "startDateTime": "2026-02-01T00:00:00Z",
    "endDateTime": "2026-05-02T23:59:59Z",
    "status": "DRAFT",
}
ORDER_RESPONSE = {
    "adServerOrderId": "ADSRV-70010",
    "externalOrderId": "IO010",
    "name": "Example order",
    "status": "DRAFT",
}
LINE_REQUEST = {
    "externalLineId": "FL0001",
    "name": "CTV flight FL0001",
    "productCode": "ADS_CTV_Impressions",
    "lineItemType": "STANDARD",
    "costType": "CPM",
    "costPerUnit": {"currencyCode": "USD", "microAmount": 35700000},
    "primaryGoal": {"goalType": "LIFETIME", "unitType": "IMPRESSIONS", "units": 10000000},
    "startDateTime": "2026-02-01T00:00:00Z",
    "endDateTime": "2026-05-02T23:59:59Z",
    "netCpm": "35.70",
}
LINE_RESPONSE = {"lineItemId": "LI-80000", "externalLineId": "FL0001", "status": "READY"}
FORECAST_REQUEST = {
    "productCode": "ADS_CTV_Impressions",
    "startDate": "2027-01-01",
    "endDate": "2027-01-31",
    "impressions": 2000000,
    "targeting": {"geo": ["US"], "device": ["CTV"]},
}
FORECAST_RESPONSE = {
    "available": 1650000,
    "contended": 350000,
    "confidence": 0.82,
    "feasible": True,
    "unit": "impressions",
}
DELIVERY_ROW = {
    "delivery_id": "FL0001-2026-02-01",
    "flight_id": "FL0001",
    "ad_server_line_item_id": "LI-80000",
    "order_id": "IO010",
    "product_code": "ADS_CTV_Impressions",
    "delivery_date": "2026-02-01T00:00:00Z",
    "impressions": 96383,
    "clicks": 210,
    "completed_views": 65476,
    "viewable_impressions": 55988,
    "spend": 3440.87,
}
DELIVERY_RESPONSE = {"date": "2026-12-05", "rows": [DELIVERY_ROW]}
SSP_DEAL_REQUEST = {
    "dealId": "VIEW-PR-1001",
    "name": "Example programmatic guaranteed deal",
    "type": "Programmatic Guaranteed",
    "auctionType": "FIXED_PRICE",
    "floorCpm": "26.00",
    "currencyCode": "USD",
    "startDate": "2026-10-01",
    "endDate": "2026-12-31",
    "buyerSeats": ["seat-123"],
}
SSP_DEAL_RESPONSE = {"dealId": "VIEW-PR-1001", "status": "ACTIVE"}
SSP_STATS = {"dealId": "VIEW-PR-1001", "bids": 1200, "wins": 610, "avgClearingCpm": 19.4, "currencyCode": "USD"}
DSP_ACCEPT_REQUEST = {"buyerSeat": "seat-123", "advertiserId": "ADV-5001", "bidStrategy": "FIXED_CPM"}
DSP_ACCEPT_RESPONSE = {"accepted": True, "dealId": "VIEW-PR-1001", "seat": "seat-123"}
BID_ROW = {
    "bid_id": "BID00001",
    "deal_id": "VIEW-PM-1005",
    "timestamp": "2026-11-10T04:38:00Z",
    "dsp": "Bidwise DSP",
    "ssp": "Pixel Exchange",
    "bid_cpm": 23.05,
    "floor_cpm": 18.0,
    "won": False,
    "clearing_cpm": None,
    "placement": "article_inline",
}
BID_RESPONSE = {"dealId": "VIEW-PM-1005", "rows": [BID_ROW]}
ERP_ORDER_REQUEST = {
    "externalId": "IO010",
    "entity": {"externalId": "A022", "type": "customer"},
    "tranDate": "2026-02-01",
    "currency": {"id": "USD"},
    "memo": "View insertion order IO010",
    "item": {
        "items": [
            {
                "item": {"externalId": "ADS_CTV_Impressions"},
                "quantity": 1,
                "rate": 367200.0,
                "description": "Insertion order total",
            }
        ]
    },
}
ERP_ORDER_RESPONSE = {"erpSalesOrderId": "ERP-SO-9010", "externalId": "IO010", "status": "Pending Fulfillment"}
ERP_INVOICE = {
    "erpInvoiceId": "ERP-INV-20002",
    "externalId": "INV0001",
    "tranId": "ERP-INV-20002",
    "tranDate": "2026-02-28",
    "dueDate": "2026-04-29",
    "amount": 112316.15,
    "amountRemaining": 0,
    "status": "Paid",
    "entity": {"externalId": "A022"},
}
BUYER_REQUEST = {
    "proposalId": "PROP-1001",
    "buyerName": "Harbor & Pine Agency",
    "productCode": "ADS_CTV_Impressions",
    "impressions": 2000000,
    "proposedCpm": "20.00",
    "currencyCode": "USD",
    "round": 1,
    "flightStart": "2027-01-01",
    "flightEnd": "2027-01-31",
}
BUYER_RESPONSE = {
    "proposalId": "PROP-1001",
    "decision": "reject",
    "counterCpm": "33.60",
    "floorCpm": "33.60",
    "listCpm": "42.00",
    "bookable": False,
    "humanRequired": False,
    "message": "Proposed CPM is below the floor.",
}
REACH = {"reach": 420000, "frequency": 3.1, "onTargetPct": 0.71, "note": "example data"}
LEAD_SCORE = {"email": "quinn.foster1@example.test", "score": 82}
LEAD_SCORE_RESPONSE = {"ok": True}
OVERLAP_REQUEST = {"advertiserSegmentId": "seg-abc", "publisherSegmentId": "view-sports-fans"}
OVERLAP_RESPONSE = {"overlapPct": 0.18, "matchedHouseholdsBand": "100k-250k"}


def webhook(event: str, source: str, data: dict) -> dict:
    return {"event": event, "sentAt": "2026-12-06T06:00:00Z", "source": source, "data": data}


WEBHOOKS = {
    "adserver.delivery.ready": webhook("delivery.daily.ready", "view-ad-server-mock", DELIVERY_ROW),
    "ssp.deal.activated": webhook("deal.activated", "view-ssp-mock", SSP_DEAL_RESPONSE),
    "dsp.bid.won": webhook(
        "bid.won",
        "view-dsp-mock",
        {**BID_ROW, "won": True, "clearing_cpm": 22.1},
    ),
    "erp.payment.applied": webhook(
        "payment.applied",
        "view-erp-mock",
        {
            "externalId": "PAY0001",
            "tranDate": "2026-04-06",
            "payment": 112316.15,
            "method": "ACH",
            "apply": {"items": [{"doc": {"externalId": "INV0001"}, "amount": 112316.15}]},
        },
    ),
    "buyer.negotiation.round": webhook("negotiation.round", "view-buyer-mock", BUYER_REQUEST),
}


def schemas() -> dict[str, dict]:
    money = prop("string", "Decimal string with two places, such as 35.70.")
    return {
        "adserver/order.request": object_schema(
            {
                "name": prop("string", "Order name, shaped like a Google Ad Manager order."),
                "advertiserId": prop("string", "Ad server advertiser id."),
                "externalOrderId": prop("string", "View insertion order key."),
                "traffickerId": prop("string", "Trafficker persona key."),
                "currencyCode": prop("string", "ISO currency."),
                "startDateTime": prop("string", "Inclusive start.", format="date-time"),
                "endDateTime": prop("string", "Inclusive end.", format="date-time"),
                "status": prop("string", "DRAFT or APPROVED."),
            },
            ["name", "advertiserId", "externalOrderId", "currencyCode", "startDateTime", "endDateTime"],
            "Create an ad server order. Field names follow the Google Ad Manager order shape.",
        ),
        "adserver/order.response": object_schema(
            {
                "adServerOrderId": prop("string", "Ad server id."),
                "externalOrderId": prop("string", "View key."),
                "name": prop("string", "Order name."),
                "status": prop("string", "Status."),
            },
            ["adServerOrderId", "status"],
            "Ad server order, created.",
        ),
        "adserver/line-item.request": object_schema(
            {
                "externalLineId": prop("string", "View flight key."),
                "name": prop("string", "Line name."),
                "productCode": prop("string", "View product code."),
                "lineItemType": prop("string", "STANDARD, like a GAM line item type."),
                "costType": prop("string", "CPM."),
                "costPerUnit": object_schema(
                    {
                        "currencyCode": prop("string", "ISO currency."),
                        "microAmount": prop("integer", "Price in millionths of the currency unit, the GAM costPerUnit convention."),
                    },
                    ["currencyCode", "microAmount"],
                    "GAM-style cost per unit.",
                ),
                "primaryGoal": object_schema(
                    {
                        "goalType": prop("string", "LIFETIME."),
                        "unitType": prop("string", "IMPRESSIONS."),
                        "units": prop("integer", "Goal impressions."),
                    },
                    ["goalType", "unitType", "units"],
                    "GAM-style primary goal.",
                ),
                "startDateTime": prop("string", "Start.", format="date-time"),
                "endDateTime": prop("string", "End.", format="date-time"),
                "netCpm": money,
            },
            ["externalLineId", "productCode", "costType", "netCpm", "primaryGoal"],
            "Create a line item. costPerUnit.microAmount mirrors Google Ad Manager; netCpm is the View field.",
        ),
        "adserver/line-item.response": object_schema(
            {
                "lineItemId": prop("string", "Ad server line id."),
                "externalLineId": prop("string", "View flight key."),
                "status": prop("string", "READY."),
            },
            ["lineItemId", "status"],
            "Line item, created.",
        ),
        "adserver/forecast.request": object_schema(
            {
                "productCode": prop("string", "Product code."),
                "startDate": prop("string", "Start date.", format="date"),
                "endDate": prop("string", "End date.", format="date"),
                "impressions": prop("integer", "Requested impressions."),
                "targeting": object_schema(
                    {
                        "geo": {"type": "array", "items": {"type": "string"}},
                        "device": {"type": "array", "items": {"type": "string"}},
                    },
                    ["geo"],
                    "Coarse targeting.",
                ),
            },
            ["productCode", "startDate", "endDate", "impressions"],
            "Availability forecast request.",
        ),
        "adserver/forecast.response": object_schema(
            {
                "available": prop("integer", "Impressions the mock says are free."),
                "contended": prop("integer", "Impressions already spoken for."),
                "confidence": prop("number", "0 to 1."),
                "feasible": prop("boolean", "True when the request fits in available."),
                "unit": prop("string", "impressions."),
            },
            ["available", "contended", "confidence", "feasible"],
            "Availability forecast. Example numbers, not a measured audience.",
        ),
        "adserver/delivery.response": object_schema(
            {
                "date": prop("string", "Report date.", format="date"),
                "rows": {"type": "array", "items": {"type": "object"}},
            },
            ["rows"],
            "Daily delivery report. Row shape matches data/csv/delivery_daily.csv.",
        ),
        "ssp/deal.request": object_schema(
            {
                "dealId": prop("string", "Deal id."),
                "name": prop("string", "Deal name."),
                "type": prop("string", "PMP or Programmatic Guaranteed."),
                "auctionType": prop("string", "FIXED_PRICE or PRIVATE_AUCTION."),
                "floorCpm": money,
                "currencyCode": prop("string", "ISO currency."),
                "startDate": prop("string", "Start.", format="date"),
                "endDate": prop("string", "End.", format="date"),
                "buyerSeats": {"type": "array", "items": {"type": "string"}},
            },
            ["dealId", "type", "floorCpm"],
            "Create a deal on the SSP.",
        ),
        "ssp/deal.response": object_schema(
            {"dealId": prop("string", "Deal id."), "status": prop("string", "ACTIVE.")},
            ["dealId", "status"],
            "Deal, created.",
        ),
        "ssp/stats.response": object_schema(
            {
                "dealId": prop("string", "Deal id."),
                "bids": prop("integer", "Bid count."),
                "wins": prop("integer", "Win count."),
                "avgClearingCpm": prop("number", "Average clearing CPM."),
                "currencyCode": prop("string", "ISO currency."),
            },
            ["dealId", "bids", "wins"],
            "Deal performance.",
        ),
        "dsp/accept.request": object_schema(
            {
                "buyerSeat": prop("string", "DSP seat."),
                "advertiserId": prop("string", "Advertiser id."),
                "bidStrategy": prop("string", "FIXED_CPM or other."),
            },
            ["buyerSeat"],
            "DSP accepts a deal.",
        ),
        "dsp/accept.response": object_schema(
            {
                "accepted": prop("boolean", "True when the seat took the deal."),
                "dealId": prop("string", "Deal id."),
                "seat": prop("string", "Seat."),
            },
            ["accepted"],
            "Accept result.",
        ),
        "dsp/bidlogs.response": object_schema(
            {"dealId": prop("string", "Deal id."), "rows": {"type": "array", "items": {"type": "object"}}},
            ["rows"],
            "Bid log extract. Row shape matches data/csv/bid_logs.csv.",
        ),
        "erp/salesorder.request": object_schema(
            {
                "externalId": prop("string", "View insertion order key."),
                "entity": object_schema(
                    {
                        "externalId": prop("string", "Bill-to account key."),
                        "type": prop("string", "customer."),
                    },
                    ["externalId"],
                    "NetSuite-style entity.",
                ),
                "tranDate": prop("string", "Transaction date.", format="date"),
                "currency": object_schema({"id": prop("string", "Currency id.")}, ["id"], "Currency."),
                "memo": prop("string", "Memo."),
                "item": {"type": "object"},
            },
            ["externalId", "entity", "item"],
            "Create a sales order. The body is NetSuite-like (entity, tranDate, item.items).",
        ),
        "erp/salesorder.response": object_schema(
            {
                "erpSalesOrderId": prop("string", "ERP id."),
                "externalId": prop("string", "View key."),
                "status": prop("string", "Status."),
            },
            ["erpSalesOrderId"],
            "Sales order, created.",
        ),
        "erp/invoice.response": object_schema(
            {
                "erpInvoiceId": prop("string", "ERP invoice id."),
                "externalId": prop("string", "View invoice key."),
                "tranId": prop("string", "NetSuite tranId."),
                "tranDate": prop("string", "Invoice date.", format="date"),
                "dueDate": prop("string", "Due date.", format="date"),
                "amount": prop("number", "Amount."),
                "amountRemaining": prop("number", "Open amount."),
                "status": prop("string", "Paid, Open, or Overdue."),
                "entity": {"type": "object"},
            },
            ["erpInvoiceId", "amount", "status"],
            "Invoice status. NetSuite-like tranId and entity.",
        ),
        "buyer/negotiation.request": object_schema(
            {
                "proposalId": prop("string", "Proposal id."),
                "buyerName": prop("string", "Buyer name."),
                "productCode": prop("string", "Product code."),
                "impressions": prop("integer", "Raw impressions."),
                "proposedCpm": money,
                "currencyCode": prop("string", "ISO currency."),
                "round": prop("integer", "Round number, starting at 1."),
                "flightStart": prop("string", "Flight start.", format="date"),
                "flightEnd": prop("string", "Flight end.", format="date"),
            },
            ["proposalId", "productCode", "proposedCpm", "impressions", "round"],
            "Outside buyer offer. The live path is the MCP tool negotiate_deal; this is the HTTP shape.",
        ),
        "buyer/negotiation.response": object_schema(
            {
                "proposalId": prop("string", "Proposal id."),
                "decision": prop("string", "reject, escalate, or accept."),
                "counterCpm": money,
                "floorCpm": money,
                "listCpm": money,
                "bookable": prop("boolean", "True only when the offer is accepted."),
                "humanRequired": prop("boolean", "True when a person must approve."),
                "message": prop("string", "Short reason."),
            },
            ["decision", "counterCpm", "floorCpm", "bookable"],
            "View's answer to a buyer offer. bookable is never true below the floor.",
        ),
        "measurement/reach.response": object_schema(
            {
                "reach": prop("integer", "Example reach."),
                "frequency": prop("number", "Example frequency."),
                "onTargetPct": prop("number", "Example on-target share."),
                "note": prop("string", "Marks the body as example data."),
            },
            ["reach", "note"],
            "Carried from the starter collection. Example measurement, not a study result.",
        ),
        "marketing/lead-score.request": object_schema(
            {"email": prop("string", "Lead email."), "score": prop("integer", "Score.")},
            ["email", "score"],
            "Lead score update from the starter collection.",
        ),
        "marketing/lead-score.response": object_schema(
            {"ok": prop("boolean", "Accepted.")},
            ["ok"],
            "Lead score result.",
        ),
        "cleanroom/overlap.request": object_schema(
            {
                "advertiserSegmentId": prop("string", "Advertiser segment."),
                "publisherSegmentId": prop("string", "Publisher segment."),
            },
            ["advertiserSegmentId", "publisherSegmentId"],
            "Clean room overlap request from the starter collection.",
        ),
        "cleanroom/overlap.response": object_schema(
            {
                "overlapPct": prop("number", "Example overlap."),
                "matchedHouseholdsBand": prop("string", "Band, not an exact count."),
            },
            ["overlapPct", "matchedHouseholdsBand"],
            "Clean room overlap. Example band, not a measured audience.",
        ),
        "webhook/envelope": object_schema(
            {
                "event": prop("string", "Event name."),
                "sentAt": prop("string", "When the mock sent it.", format="date-time"),
                "source": prop("string", "Mock system name."),
                "data": {"type": "object"},
            },
            ["event", "sentAt", "source", "data"],
            "Webhook envelope used by every external system in this repo.",
        ),
    }


SAMPLES = {
    "adserver/order.request": ORDER_REQUEST,
    "adserver/order.response": ORDER_RESPONSE,
    "adserver/line-item.request": LINE_REQUEST,
    "adserver/line-item.response": LINE_RESPONSE,
    "adserver/forecast.request": FORECAST_REQUEST,
    "adserver/forecast.response": FORECAST_RESPONSE,
    "adserver/delivery.response": DELIVERY_RESPONSE,
    "ssp/deal.request": SSP_DEAL_REQUEST,
    "ssp/deal.response": SSP_DEAL_RESPONSE,
    "ssp/stats.response": SSP_STATS,
    "dsp/accept.request": DSP_ACCEPT_REQUEST,
    "dsp/accept.response": DSP_ACCEPT_RESPONSE,
    "dsp/bidlogs.response": BID_RESPONSE,
    "erp/salesorder.request": ERP_ORDER_REQUEST,
    "erp/salesorder.response": ERP_ORDER_RESPONSE,
    "erp/invoice.response": ERP_INVOICE,
    "buyer/negotiation.request": BUYER_REQUEST,
    "buyer/negotiation.response": BUYER_RESPONSE,
    "measurement/reach.response": REACH,
    "marketing/lead-score.request": LEAD_SCORE,
    "marketing/lead-score.response": LEAD_SCORE_RESPONSE,
    "cleanroom/overlap.request": OVERLAP_REQUEST,
    "cleanroom/overlap.response": OVERLAP_RESPONSE,
}


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def test_script(status: int, pointer: str) -> str:
    return f"""pm.test("HTTP status is {status}", function () {{
  pm.expect(pm.response.code).to.eql({status});
}});
pm.test("JSON body has {pointer}", function () {{
  const body = pm.response.json();
  pm.expect(body).to.have.property("{pointer}");
}});
"""


def request_item(name, method, path, body, response_body, status, pointer, query=None):
    url = "{{baseUrl}}" + path
    if query:
        url += "?" + "&".join(f"{key}={value}" for key, value in query)
    parts = [part for part in path.strip("/").split("/") if part]
    url_obj = {"raw": url, "host": ["{{baseUrl}}"], "path": parts}
    if query:
        url_obj["query"] = [{"key": key, "value": value} for key, value in query]
    item = {
        "name": name,
        "event": [{"listen": "test", "script": {"type": "text/javascript", "exec": test_script(status, pointer).splitlines()}}],
        "request": {
            "method": method,
            "header": [
                {"key": "Content-Type", "value": "application/json"},
                {"key": "Idempotency-Key", "value": "{{$guid}}"},
            ],
            "url": url_obj,
            "description": name,
        },
        "response": [
            {
                "name": f"{name} - example",
                "originalRequest": {"method": method, "url": {"raw": url}},
                "code": status,
                "header": [{"key": "Content-Type", "value": "application/json"}],
                "body": json.dumps(response_body, indent=2),
            }
        ],
    }
    if body is not None:
        item["request"]["body"] = {"mode": "raw", "raw": json.dumps(body, indent=2)}
    return item


def collection() -> dict:
    received = {"received": True}
    return {
        "info": {
            "name": "View Simulated External Systems (fictional)",
            "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json",
            "description": "Mock contracts for the fictional View ad business. Import this collection and create a Postman mock server; the saved examples are the responses. Ad server bodies follow the Google Ad Manager order, line item, and forecast shape. ERP bodies are NetSuite-like. None of these systems are the real vendors.",
        },
        "variable": [
            {"key": "baseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "adServerOrderId", "value": "ADSRV-70010"},
            {"key": "dealId", "value": "VIEW-PR-1001"},
            {"key": "erpInvoiceId", "value": "ERP-INV-20002"},
        ],
        "item": [
            {
                "name": "Ad Server",
                "description": "Google Ad Manager-shaped order, line item, forecast, and delivery.",
                "item": [
                    request_item("Create order", "POST", "/adserver/v1/orders", ORDER_REQUEST, ORDER_RESPONSE, 201, "adServerOrderId"),
                    request_item("Create line item", "POST", "/adserver/v1/orders/{{adServerOrderId}}/lineitems", LINE_REQUEST, LINE_RESPONSE, 201, "lineItemId"),
                    request_item("Availability forecast", "POST", "/adserver/v1/forecast", FORECAST_REQUEST, FORECAST_RESPONSE, 200, "available"),
                    request_item("Daily delivery report", "GET", "/adserver/v1/reports/delivery", None, DELIVERY_RESPONSE, 200, "rows", query=[("date", "2026-12-05")]),
                    request_item("Delivery webhook", "POST", "/adserver/v1/webhooks/delivery", WEBHOOKS["adserver.delivery.ready"], received, 200, "received"),
                ],
            },
            {
                "name": "SSP",
                "description": "Deal create, stats, and an activation webhook.",
                "item": [
                    request_item("Create deal", "POST", "/ssp/v1/deals", SSP_DEAL_REQUEST, SSP_DEAL_RESPONSE, 201, "dealId"),
                    request_item("Deal performance", "GET", "/ssp/v1/deals/{{dealId}}/stats", None, SSP_STATS, 200, "bids"),
                    request_item("Deal activated webhook", "POST", "/ssp/v1/webhooks/deal-activated", WEBHOOKS["ssp.deal.activated"], received, 200, "received"),
                ],
            },
            {
                "name": "DSP",
                "description": "Seat accept, bid log extract, and a win webhook.",
                "item": [
                    request_item("Accept deal", "POST", "/dsp/v1/deals/{{dealId}}/accept", DSP_ACCEPT_REQUEST, DSP_ACCEPT_RESPONSE, 200, "accepted"),
                    request_item("Bid log extract", "GET", "/dsp/v1/bidlogs", None, BID_RESPONSE, 200, "rows", query=[("dealId", "{{dealId}}")]),
                    request_item("Bid won webhook", "POST", "/dsp/v1/webhooks/bid-won", WEBHOOKS["dsp.bid.won"], received, 200, "received"),
                ],
            },
            {
                "name": "ERP",
                "description": "NetSuite-like sales order, invoice, and customer payment webhook.",
                "item": [
                    request_item("Create sales order", "POST", "/erp/v1/salesorders", ERP_ORDER_REQUEST, ERP_ORDER_RESPONSE, 201, "erpSalesOrderId"),
                    request_item("Invoice status", "GET", "/erp/v1/invoices/{{erpInvoiceId}}", None, ERP_INVOICE, 200, "erpInvoiceId"),
                    request_item("Payment webhook", "POST", "/erp/v1/webhooks/payment-applied", WEBHOOKS["erp.payment.applied"], received, 200, "received"),
                ],
            },
            {
                "name": "Outside buyer",
                "description": "HTTP shape of a buyer offer. The runnable negotiation is the MCP buyer script, not this mock.",
                "item": [
                    request_item("Submit offer", "POST", "/buyer/v1/proposals", BUYER_REQUEST, BUYER_RESPONSE, 200, "decision"),
                    request_item("Negotiation webhook", "POST", "/buyer/v1/webhooks/negotiation", WEBHOOKS["buyer.negotiation.round"], received, 200, "received"),
                ],
            },
            {
                "name": "Measurement",
                "description": "Carried from the starter collection. Example numbers only.",
                "item": [
                    request_item("Audience measurement", "GET", "/measurement/v1/campaigns/{{adServerOrderId}}/reach", None, REACH, 200, "reach"),
                ],
            },
            {
                "name": "Marketing automation",
                "description": "Carried from the starter collection.",
                "item": [
                    request_item("Lead score update", "POST", "/mkt/v1/leads/score", LEAD_SCORE, LEAD_SCORE_RESPONSE, 200, "ok"),
                ],
            },
            {
                "name": "Clean room",
                "description": "Carried from the starter collection. Returns a band, not an exact count.",
                "item": [
                    request_item("Audience overlap", "POST", "/cleanroom/v1/overlap", OVERLAP_REQUEST, OVERLAP_RESPONSE, 200, "overlapPct"),
                ],
            },
        ],
    }


def main() -> None:
    for key, document in schemas().items():
        write_json(SCHEMA_DIR / f"{key}.schema.json", document)
    for key, payload in SAMPLES.items():
        write_json(SAMPLE_DIR / f"{key}.json", payload)
    for name, payload in WEBHOOKS.items():
        write_json(WEBHOOK_DIR / f"{name}.json", payload)
    document = collection()
    write_json(POSTMAN, document)
    count = sum(len(folder["item"]) for folder in document["item"])
    print(f"Wrote schemas, samples, webhooks, and {count} Postman requests.")


if __name__ == "__main__":
    main()
