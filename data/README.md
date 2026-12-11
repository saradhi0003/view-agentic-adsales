# View simulated dataset (fictional)

View is a fictional ad-supported news platform. Every company, person, price, and number here is invented example data.

Regenerate with `python3 data/generate.py`. The seed is 42, so the CSVs in `data/csv/` come back the same. Keys (`A001`, `O001`, `Q001`, `IO001`, `FL0001`) stay consistent across files. Loaders map each key to `View_Key__c` and upsert in the order in `scripts/load/map_and_load.py`.

| File | Rows | Loads into | Notes |
|---|---|---|---|
| users_personas.csv | 20 | Not loaded | Too few full Salesforce licenses on a Developer Edition to create these users. Assign permission sets by hand. |
| accounts.csv | 30 | Account | Holding companies, agencies, advertisers, brands, two programmatic partners. |
| agency_advertiser_relationships.csv | 10 | Agency_Relationship__c | Who buys for whom, and who is billed. |
| contacts.csv | 56 | Contact | Two contacts on each agency, advertiser, brand, and partner. |
| products.csv | 22 | Product2 | `ADS_` codes. Some were already in the legacy CPQ org; the loader updates those by ProductCode. |
| pricebook_entries.csv | 22 | PricebookEntry | Price book name is `AdSales Rate Card – Always-On 2026` (en dash). Floor is 80 percent of list. |
| product_options.csv | 20 | CPQ product options, later | Phase 1 loads only the small nested bundle in `cpq/slice/`. |
| marketing_campaigns.csv | 4 | Campaign | Marketing campaigns, not ad campaigns. |
| leads.csv | 40 | Lead | Converted leads are loaded as open leads. Original status is `View_Status__c`. |
| campaign_members.csv | 65 | CampaignMember | Status is Sent. The sample response is `View_Response__c`. |
| opportunities.csv | 60 | Opportunity | Stage names are mapped onto a default sales process. |
| quotes.csv | 60 | SBQQ__Quote__c in the CPQ org, Quote otherwise | Approval flags use the example thresholds 15 percent and 20 percent. |
| quote_lines.csv | 231 | SBQQ__QuoteLine__c, opt-in | Target state. Prefer the quote line editor so CPQ calculates. |
| orders_ios.csv | 20 | Insertion_Order__c | Closed-won quotes. Ad server and ERP ids match the mocks. |
| flights.csv | 27 | Flight__c | One row per impression line. |
| delivery_daily.csv | 2133 | Data 360, and Delivery_Daily__c on the Agentforce org | Impression logs stay out of the CPQ org. |
| programmatic_deals.csv | 12 | Programmatic_Deal__c | PMP and programmatic guaranteed. |
| bid_logs.csv | 1500 | Data 360 | Bid, floor, win, clearing price. |
| invoices.csv | 58 | Invoice__c and the ERP mock | Monthly, billed on delivered spend. |
| payments.csv | 29 | Payment__c and the ERP mock | |
| cases.csv | 30 | Case | Under-delivery, makegood, creative, billing. |

The Postman collection is `postman/View_External_Systems.postman_collection.json` (run `python3 external/build_contracts.py`). The data generator also writes a raw copy under `data/generated/`, which is gitignored.
