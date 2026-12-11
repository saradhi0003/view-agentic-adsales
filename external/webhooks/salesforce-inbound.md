# Inbound webhooks (mocks → Salesforce)

No Apex REST classes or Platform Event types are deployed in this repo yet. When you wire integrations, point the external mocks at the targets below and use the sample envelopes in `external/webhooks/`.

| Mock source | Sample payload | Intended Salesforce target | Suggested Named Credential (callout label) |
|---|---|---|---|
| Ad server daily delivery | `adserver.delivery.ready.json` | **Platform Event** `View_Delivery_Daily__e` (custom) with fields mirroring `Delivery_Daily__c`, or **Apex REST** `POST /services/apexrest/view/v1/delivery` | `View_Ad_Server` |
| SSP deal activated | `ssp.deal.activated.json` | **Apex REST** `POST /services/apexrest/view/v1/programmatic/deals` updating `Programmatic_Deal__c` | `View_SSP` |
| DSP bid won | `dsp.bid.won.json` | **Platform Event** `View_Programmatic_Win__e` or Flow-subscribed HTTP | `View_DSP` |
| ERP payment applied | `erp.payment.applied.json` | **Apex REST** `POST /services/apexrest/view/v1/payments` creating `Payment__c` and closing `Invoice__c` | `View_ERP` |
| Outside buyer negotiation round | `buyer.negotiation.round.json` | **Apex REST** `POST /services/apexrest/view/v1/negotiations` or Agentforce invocable feeding the proposal agent | `View_Buyer_Agent` |

## Example delivery envelope

```json
{
  "event": "delivery.daily.ready",
  "sentAt": "2026-12-06T06:00:00Z",
  "source": "view-ad-server-mock",
  "data": {
    "delivery_id": "FL0001-2026-02-01",
    "flight_id": "FL0001",
    "order_id": "IO010",
    "impressions": 96383,
    "clicks": 210,
    "completed_views": 65476
  }
}
```

Salesforce would map `flight_id` → `Flight__c.View_Key__c`, upsert `Delivery_Daily__c`, and let `ViewPacingService` read the same keys as `data/csv/delivery_daily.csv`.

## Payment applied

`erp.payment.applied.json` references `INV0001` / `PAY0001` from the seed CSVs. A REST handler would match `Invoice__c.ERP_Invoice_Id__c` = `ERP-INV-20002` and set `Status__c` to Paid.

## Buyer counter-offer

The MCP path (`negotiate_deal`) is canonical for demos. The HTTP mock posts the same shape as round 1 in `buyer.negotiation.round.json` (Harbor & Pine, 20.00 CPM, below the 33.60 floor). Salesforce should treat `decision: reject | escalate | accept` like `ViewPricingService`.