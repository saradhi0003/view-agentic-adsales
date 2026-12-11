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
POSTMAN = ROOT / "postman" / "View_External_Systems.postman_collection.json"
POSTMAN_ENV_LOCAL = ROOT / "postman" / "view-external-systems.local.postman_environment.json"
POSTMAN_ENV_SUPABASE = ROOT / "postman" / "view-external-systems.supabase.postman_environment.json"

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
ERP_INVOICE_REQUEST = {
    "externalId": "INV0001",
    "insertionOrderId": "IO010",
    "entity": {"externalId": "A022", "type": "customer"},
    "tranDate": "2026-02-28",
    "dueDate": "2026-04-29",
    "currency": {"id": "USD"},
    "amount": 112316.15,
    "memo": "View invoice for IO010 broadcast month",
}
ERP_INVOICE_CREATE_RESPONSE = {
    "erpInvoiceId": "ERP-INV-20002",
    "externalId": "INV0001",
    "tranId": "ERP-INV-20002",
    "status": "Open",
}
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
BUYER_RESPONSE_ESCALATE = {
    "proposalId": "PROP-1001",
    "decision": "escalate",
    "counterCpm": "33.60",
    "floorCpm": "33.60",
    "listCpm": "42.00",
    "bookable": False,
    "humanRequired": True,
    "message": "Discount is at or above 15 percent; a person must approve.",
}
REACH = {
    "campaignId": "IO010",
    "adServerOrderId": "ADSRV-70010",
    "reach": 420000,
    "frequency": 3.1,
    "onTargetPct": 0.71,
    "note": "example data",
}
LIFT = {
    "campaignId": "IO010",
    "adServerOrderId": "ADSRV-70010",
    "liftPct": 0.12,
    "confidenceInterval": [0.08, 0.16],
    "exposedConversions": 4500,
    "controlConversions": 4018,
    "significant": True,
    "note": "example study",
}
ATTRIBUTION = {
    "campaignId": "IO010",
    "adServerOrderId": "ADSRV-70010",
    "attributionModel": "last_touch",
    "channels": [
        {"channel": "CTV", "attributedConversions": 3200, "share": 0.71},
        {"channel": "Display", "attributedConversions": 890, "share": 0.2},
        {"channel": "Sponsorship", "attributedConversions": 410, "share": 0.09},
    ],
    "note": "example data",
}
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
        "erp/invoice.request": object_schema(
            {
                "externalId": prop("string", "View invoice key."),
                "insertionOrderId": prop("string", "View insertion order key."),
                "entity": {"type": "object"},
                "tranDate": prop("string", "Invoice date.", format="date"),
                "dueDate": prop("string", "Due date.", format="date"),
                "currency": {"type": "object"},
                "amount": prop("number", "Amount."),
                "memo": prop("string", "Memo."),
            },
            ["externalId", "insertionOrderId", "entity", "amount"],
            "Create an invoice from an insertion order.",
        ),
        "erp/invoice.create.response": object_schema(
            {
                "erpInvoiceId": prop("string", "ERP invoice id."),
                "externalId": prop("string", "View invoice key."),
                "tranId": prop("string", "NetSuite tranId."),
                "status": prop("string", "Open or Paid."),
            },
            ["erpInvoiceId", "status"],
            "Invoice, created.",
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
        "buyer/negotiation.escalate.response": object_schema(
            {
                "proposalId": prop("string", "Proposal id."),
                "decision": prop("string", "escalate when discount threshold hit."),
                "counterCpm": money,
                "floorCpm": money,
                "listCpm": money,
                "bookable": prop("boolean", "False while waiting on approval."),
                "humanRequired": prop("boolean", "True for 15 percent discount rule."),
                "message": prop("string", "Short reason."),
            },
            ["decision", "humanRequired", "floorCpm"],
            "View escalation at the 33.60 floor (20 percent off list).",
        ),
        "measurement/reach.response": object_schema(
            {
                "campaignId": prop("string", "View insertion order key."),
                "adServerOrderId": prop("string", "Ad server order id."),
                "reach": prop("integer", "Example reach."),
                "frequency": prop("number", "Example frequency."),
                "onTargetPct": prop("number", "Example on-target share."),
                "note": prop("string", "Marks the body as example data."),
            },
            ["reach", "note"],
            "Audience reach for a campaign. Example measurement, not a study result.",
        ),
        "measurement/lift.response": object_schema(
            {
                "campaignId": prop("string", "View insertion order key."),
                "adServerOrderId": prop("string", "Ad server order id."),
                "liftPct": prop("number", "Relative lift."),
                "confidenceInterval": {"type": "array", "items": {"type": "number"}},
                "exposedConversions": prop("integer", "Conversions in exposed group."),
                "controlConversions": prop("integer", "Conversions in control."),
                "significant": prop("boolean", "Statistical significance flag."),
                "note": prop("string", "Example study marker."),
            },
            ["campaignId", "liftPct", "note"],
            "Campaign lift study result. Example data.",
        ),
        "measurement/attribution.response": object_schema(
            {
                "campaignId": prop("string", "View insertion order key."),
                "adServerOrderId": prop("string", "Ad server order id."),
                "attributionModel": prop("string", "Model name."),
                "channels": {"type": "array", "items": {"type": "object"}},
                "note": prop("string", "Example data marker."),
            },
            ["campaignId", "channels", "note"],
            "Multi-touch attribution breakdown. Example data.",
        ),
        "common/error.response": object_schema(
            {
                "error": object_schema(
                    {
                        "code": prop("string", "Machine-readable code."),
                        "message": prop("string", "Human-readable detail."),
                    },
                    ["code", "message"],
                    "Error detail.",
                )
            },
            ["error"],
            "Standard error body for mock 4xx responses.",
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
    "erp/invoice.request": ERP_INVOICE_REQUEST,
    "erp/invoice.create.response": ERP_INVOICE_CREATE_RESPONSE,
    "erp/invoice.response": ERP_INVOICE,
    "buyer/negotiation.request": BUYER_REQUEST,
    "buyer/negotiation.response": BUYER_RESPONSE,
    "buyer/negotiation.escalate.response": BUYER_RESPONSE_ESCALATE,
    "measurement/reach.response": REACH,
    "measurement/lift.response": LIFT,
    "measurement/attribution.response": ATTRIBUTION,
    "common/error.response": {"error": {"code": "example", "message": "example"}},
    "marketing/lead-score.request": LEAD_SCORE,
    "marketing/lead-score.response": LEAD_SCORE_RESPONSE,
    "cleanroom/overlap.request": OVERLAP_REQUEST,
    "cleanroom/overlap.response": OVERLAP_RESPONSE,
}


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def api_error(code: str, message: str) -> dict:
    return {"error": {"code": code, "message": message}}


def test_script(status: int, pointer: str) -> str:
    return f"""pm.test("HTTP status is {status}", function () {{
  pm.expect(pm.response.code).to.eql({status});
}});
pm.test("JSON body has {pointer}", function () {{
  const body = pm.response.json();
  pm.expect(body).to.have.property("{pointer}");
}});
"""


def request_item(
    name,
    method,
    path,
    body,
    response_body,
    status,
    pointer,
    *,
    base_var: str,
    query=None,
    error_status: int = 400,
    error_response: dict | None = None,
    error_pointer: str = "error",
):
    if error_response is None:
        error_response = api_error("validation_error", f"{name} could not be processed.")
    success_name = f"{name} - success"
    error_name = f"{name} - error"
    url = "{{" + base_var + "}}" + path
    if query:
        url += "?" + "&".join(f"{key}={value}" for key, value in query)
    parts = [part for part in path.strip("/").split("/") if part]
    host_var = "{{" + base_var + "}}"
    url_obj = {"raw": url, "host": [host_var], "path": parts}
    if query:
        url_obj["query"] = [{"key": key, "value": value} for key, value in query]
    headers = [
        {"key": "Content-Type", "value": "application/json"},
        {"key": "Idempotency-Key", "value": "{{$guid}}"},
        {
            "key": "x-mock-response-name",
            "value": success_name,
            "description": (
                "Postman Mock Server: set to the error example name to return the error body, "
                f'for example "{error_name}".'
            ),
        },
    ]
    item = {
        "name": name,
        "event": [
            {
                "listen": "test",
                "script": {"type": "text/javascript", "exec": test_script(status, pointer).splitlines()},
            }
        ],
        "request": {
            "method": method,
            "header": headers,
            "url": url_obj,
            "description": name,
        },
        "response": [
            {
                "name": success_name,
                "originalRequest": {"method": method, "url": {"raw": url}, "header": headers},
                "status": "OK" if status < 400 else "Created",
                "code": status,
                "_postman_previewlanguage": "json",
                "header": [{"key": "Content-Type", "value": "application/json"}],
                "body": json.dumps(response_body, indent=2),
            },
            {
                "name": error_name,
                "originalRequest": {"method": method, "url": {"raw": url}, "header": headers},
                "status": "Bad Request" if error_status < 500 else "Internal Server Error",
                "code": error_status,
                "_postman_previewlanguage": "json",
                "header": [{"key": "Content-Type", "value": "application/json"}],
                "body": json.dumps(error_response, indent=2),
            },
        ],
    }
    if body is not None:
        item["request"]["body"] = {"mode": "raw", "raw": json.dumps(body, indent=2)}
    item["event"].append(
        {
            "listen": "prerequest",
            "script": {
                "type": "text/javascript",
                "exec": [
                    f'pm.request.headers.upsert({{ key: "x-mock-response-name", value: "{success_name}" }});',
                ],
            },
        }
    )
    return item


def collection() -> dict:
    received = {"received": True}
    ad = "adServerBaseUrl"
    ssp = "sspBaseUrl"
    dsp = "dspBaseUrl"
    erp = "erpBaseUrl"
    buyer = "buyerBaseUrl"
    measure = "measurementBaseUrl"
    return {
        "info": {
            "name": "View External Systems",
            "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json",
            "description": (
                "Mock contracts for the fictional View ad business (Collection v2.1). "
                "Each request has success and error saved examples for Postman Mock Server. "
                "Send header x-mock-response-name to pick an example. "
                "Keys and amounts align with data/csv (IO010, FL0001, VIEW-PR-1001, CTV floor 33.60)."
            ),
        },
        "variable": [
            {"key": "adServerBaseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "sspBaseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "dspBaseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "erpBaseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "buyerBaseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "measurementBaseUrl", "value": "https://YOUR-MOCK-ID.mock.pstmn.io"},
            {"key": "adServerOrderId", "value": "ADSRV-70010"},
            {"key": "campaignId", "value": "IO010"},
            {"key": "dealId", "value": "VIEW-PR-1001"},
            {"key": "pmpDealId", "value": "VIEW-PM-1005"},
            {"key": "erpInvoiceId", "value": "ERP-INV-20002"},
        ],
        "item": [
            {
                "name": "Ad Server",
                "description": "Google Ad Manager-shaped order, line item, forecast, and delivery.",
                "item": [
                    request_item(
                        "Create order",
                        "POST",
                        "/adserver/v1/orders",
                        ORDER_REQUEST,
                        ORDER_RESPONSE,
                        201,
                        "adServerOrderId",
                        base_var=ad,
                        error_status=422,
                        error_response=api_error("invalid_order", "externalOrderId is unknown or dates are invalid."),
                    ),
                    request_item(
                        "Create line item",
                        "POST",
                        "/adserver/v1/orders/{{adServerOrderId}}/lineitems",
                        LINE_REQUEST,
                        LINE_RESPONSE,
                        201,
                        "lineItemId",
                        base_var=ad,
                        error_status=404,
                        error_response=api_error("order_not_found", "adServerOrderId was not found."),
                    ),
                    request_item(
                        "Availability forecast",
                        "POST",
                        "/adserver/v1/forecast",
                        FORECAST_REQUEST,
                        FORECAST_RESPONSE,
                        200,
                        "available",
                        base_var=ad,
                        error_status=400,
                        error_response=api_error("invalid_product", "productCode ADS_UNKNOWN is not traffickable."),
                    ),
                    request_item(
                        "Daily delivery report",
                        "GET",
                        "/adserver/v1/reports/delivery",
                        None,
                        DELIVERY_RESPONSE,
                        200,
                        "rows",
                        base_var=ad,
                        query=[("date", "2026-12-05")],
                        error_status=404,
                        error_response=api_error("report_not_ready", "No delivery rows for the requested date."),
                    ),
                    request_item(
                        "Delivery webhook (outbound sample)",
                        "POST",
                        "/adserver/v1/webhooks/delivery",
                        WEBHOOKS["adserver.delivery.ready"],
                        received,
                        200,
                        "received",
                        base_var=ad,
                        error_status=401,
                        error_response=api_error("unauthorized", "Webhook signature failed."),
                    ),
                ],
            },
            {
                "name": "SSP",
                "description": "Programmatic deal IDs (PG/PMP), performance stats, activation webhook.",
                "item": [
                    request_item(
                        "Create deal",
                        "POST",
                        "/ssp/v1/deals",
                        SSP_DEAL_REQUEST,
                        SSP_DEAL_RESPONSE,
                        201,
                        "dealId",
                        base_var=ssp,
                        error_status=409,
                        error_response=api_error("deal_exists", "dealId VIEW-PR-1001 is already active."),
                    ),
                    request_item(
                        "Deal performance",
                        "GET",
                        "/ssp/v1/deals/{{dealId}}/stats",
                        None,
                        SSP_STATS,
                        200,
                        "bids",
                        base_var=ssp,
                        error_status=404,
                        error_response=api_error("deal_not_found", "dealId was not found."),
                    ),
                    request_item(
                        "Deal activated webhook (outbound sample)",
                        "POST",
                        "/ssp/v1/webhooks/deal-activated",
                        WEBHOOKS["ssp.deal.activated"],
                        received,
                        200,
                        "received",
                        base_var=ssp,
                        error_status=401,
                        error_response=api_error("unauthorized", "Webhook signature failed."),
                    ),
                ],
            },
            {
                "name": "DSP",
                "description": "Seat accept, bid log extract, bid-won webhook.",
                "item": [
                    request_item(
                        "Accept deal",
                        "POST",
                        "/dsp/v1/deals/{{dealId}}/accept",
                        DSP_ACCEPT_REQUEST,
                        DSP_ACCEPT_RESPONSE,
                        200,
                        "accepted",
                        base_var=dsp,
                        error_status=403,
                        error_response=api_error("seat_forbidden", "buyerSeat is not entitled for this deal."),
                    ),
                    request_item(
                        "Bid log extract",
                        "GET",
                        "/dsp/v1/bidlogs",
                        None,
                        BID_RESPONSE,
                        200,
                        "rows",
                        base_var=dsp,
                        query=[("dealId", "{{pmpDealId}}")],
                        error_status=404,
                        error_response=api_error("deal_not_found", "dealId has no bid rows in the extract window."),
                    ),
                    request_item(
                        "Bid won webhook (outbound sample)",
                        "POST",
                        "/dsp/v1/webhooks/bid-won",
                        WEBHOOKS["dsp.bid.won"],
                        received,
                        200,
                        "received",
                        base_var=dsp,
                        error_status=401,
                        error_response=api_error("unauthorized", "Webhook signature failed."),
                    ),
                ],
            },
            {
                "name": "ERP",
                "description": "NetSuite-like sales order, invoice from IO, status, payment webhook.",
                "item": [
                    request_item(
                        "Create sales order",
                        "POST",
                        "/erp/v1/salesorders",
                        ERP_ORDER_REQUEST,
                        ERP_ORDER_RESPONSE,
                        201,
                        "erpSalesOrderId",
                        base_var=erp,
                        error_status=422,
                        error_response=api_error("invalid_entity", "Bill-to entity A022 was not found in ERP."),
                    ),
                    request_item(
                        "Create invoice from IO",
                        "POST",
                        "/erp/v1/invoices",
                        ERP_INVOICE_REQUEST,
                        ERP_INVOICE_CREATE_RESPONSE,
                        201,
                        "erpInvoiceId",
                        base_var=erp,
                        error_status=422,
                        error_response=api_error("io_not_billable", "insertionOrderId IO010 is not ready to invoice."),
                    ),
                    request_item(
                        "Invoice status",
                        "GET",
                        "/erp/v1/invoices/{{erpInvoiceId}}",
                        None,
                        ERP_INVOICE,
                        200,
                        "erpInvoiceId",
                        base_var=erp,
                        error_status=404,
                        error_response=api_error("invoice_not_found", "erpInvoiceId was not found."),
                    ),
                    request_item(
                        "Payment webhook (outbound sample)",
                        "POST",
                        "/erp/v1/webhooks/payment-applied",
                        WEBHOOKS["erp.payment.applied"],
                        received,
                        200,
                        "received",
                        base_var=erp,
                        error_status=401,
                        error_response=api_error("unauthorized", "Webhook signature failed."),
                    ),
                ],
            },
            {
                "name": "Outside buyer",
                "description": (
                    "Agency AI HTTP shape. Live negotiation: `cd mcp && uv run view-buyer` (MCP negotiate_deal)."
                ),
                "item": [
                    request_item(
                        "Submit offer (below floor)",
                        "POST",
                        "/buyer/v1/proposals",
                        BUYER_REQUEST,
                        BUYER_RESPONSE,
                        200,
                        "decision",
                        base_var=buyer,
                        error_status=400,
                        error_response=api_error("invalid_proposal", "impressions must be greater than zero."),
                    ),
                    request_item(
                        "Submit offer (at floor, escalates)",
                        "POST",
                        "/buyer/v1/proposals/rounds",
                        {**BUYER_REQUEST, "proposedCpm": "33.60", "round": 2},
                        BUYER_RESPONSE_ESCALATE,
                        200,
                        "decision",
                        base_var=buyer,
                        error_status=400,
                        error_response=api_error("invalid_proposal", "round must increment from the prior offer."),
                    ),
                    request_item(
                        "Negotiation webhook (outbound sample)",
                        "POST",
                        "/buyer/v1/webhooks/negotiation",
                        WEBHOOKS["buyer.negotiation.round"],
                        received,
                        200,
                        "received",
                        base_var=buyer,
                        error_status=401,
                        error_response=api_error("unauthorized", "Webhook signature failed."),
                    ),
                ],
            },
            {
                "name": "Measurement",
                "description": "Reach, lift, and attribution for campaign IO010 / ADSRV-70010.",
                "item": [
                    request_item(
                        "Campaign reach",
                        "GET",
                        "/measurement/v1/campaigns/{{campaignId}}/reach",
                        None,
                        REACH,
                        200,
                        "reach",
                        base_var=measure,
                        error_status=404,
                        error_response=api_error("campaign_not_found", "campaignId was not found."),
                    ),
                    request_item(
                        "Campaign lift",
                        "GET",
                        "/measurement/v1/campaigns/{{campaignId}}/lift",
                        None,
                        LIFT,
                        200,
                        "liftPct",
                        base_var=measure,
                        error_status=404,
                        error_response=api_error("study_not_ready", "Lift study is still in field."),
                    ),
                    request_item(
                        "Campaign attribution",
                        "GET",
                        "/measurement/v1/campaigns/{{campaignId}}/attribution",
                        None,
                        ATTRIBUTION,
                        200,
                        "channels",
                        base_var=measure,
                        error_status=404,
                        error_response=api_error("attribution_unavailable", "Attribution model is not configured."),
                    ),
                ],
            },
        ],
    }


def environments() -> tuple[dict, dict]:
    local_root = "http://127.0.0.1:8765"
    mock_root = "https://YOUR-MOCK-ID.mock.pstmn.io"

    def env(name: str, root: str) -> dict:
        return {
            "name": name,
            "values": [
                {"key": "adServerBaseUrl", "value": root, "type": "default", "enabled": True},
                {"key": "sspBaseUrl", "value": root, "type": "default", "enabled": True},
                {"key": "dspBaseUrl", "value": root, "type": "default", "enabled": True},
                {"key": "erpBaseUrl", "value": root, "type": "default", "enabled": True},
                {"key": "buyerBaseUrl", "value": root, "type": "default", "enabled": True},
                {"key": "measurementBaseUrl", "value": root, "type": "default", "enabled": True},
                {"key": "adServerOrderId", "value": "ADSRV-70010", "type": "default", "enabled": True},
                {"key": "campaignId", "value": "IO010", "type": "default", "enabled": True},
                {"key": "dealId", "value": "VIEW-PR-1001", "type": "default", "enabled": True},
                {"key": "pmpDealId", "value": "VIEW-PM-1005", "type": "default", "enabled": True},
                {"key": "erpInvoiceId", "value": "ERP-INV-20002", "type": "default", "enabled": True},
            ],
            "_postman_variable_scope": "environment",
        }

    return env("View external systems (local)", local_root), env("View external systems (mock)", mock_root)


def main() -> None:
    for key, document in schemas().items():
        write_json(SCHEMA_DIR / f"{key}.schema.json", document)
    for key, payload in SAMPLES.items():
        write_json(SAMPLE_DIR / f"{key}.json", payload)
    for name, payload in WEBHOOKS.items():
        write_json(WEBHOOK_DIR / f"{name}.json", payload)
    local_env, _mock_env = environments()
    write_json(POSTMAN_ENV_LOCAL, local_env)
    # Supabase Postman collection + environment are maintained under postman/ (not regenerated here).
    print(
        "Wrote schemas, samples, webhooks, and local Postman environment. "
        f"Collection unchanged: {POSTMAN.relative_to(ROOT)}"
    )


if __name__ == "__main__":
    main()
