# External systems

Five systems stand in for the world outside Salesforce. They are mocks. The Postman collection imports as Collection v2.1 and each request has a test script. Saved examples are what a Postman mock server returns.

| System | Shape | Samples |
|---|---|---|
| Ad server | Google Ad Manager-style order, line item (`costPerUnit.microAmount`, `primaryGoal`), forecast, daily delivery | `external/samples/adserver/` |
| DSP | Seat accept, bid log extract, bid-won webhook | `external/samples/dsp/` |
| SSP | Deal create, stats, activation webhook | `external/samples/ssp/` |
| ERP | NetSuite-like sales order (`entity`, `tranDate`, `item.items`), invoice, payment webhook | `external/samples/erp/` |
| Outside buyer | Offer and counter. The runnable negotiation is `uv run view-buyer`, which speaks MCP, not this HTTP mock | `external/samples/buyer/` |

Webhook envelopes (event, sentAt, source, data) are in `external/webhooks/`. Measurement, marketing automation, and clean room requests from the starter collection are still in the Postman file. Their numbers are example data.

```bash
python3 external/mock_server.py --port 8765
```

Point the collection variable `baseUrl` at `http://127.0.0.1:8765` if you want to click the requests locally. Schema checks in pytest validate the samples. Newman was not run here.

Named credentials are not deployed. When you have a mock URL, create one per system (No Authentication is enough for the mock) and paste that URL. A wrong named-credential file would block `force-app/main`, so they stay as a click step.
