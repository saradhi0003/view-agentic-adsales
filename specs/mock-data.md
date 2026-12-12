# Mock data: tables, counts, landing

All data is fictional example data for View App. History covers Jan to Dec 2026, with forward avails and bookings into 2027.

**Count note:** the plan Page says 31 tables. Its own table lists 20 system-of-record + 9 operational + 3 learning = **32** tables (73,083 rows). This spec lists all 32 and splits the audience table into two files, so the generator writes 33 CSVs.

## Rules
- One script: extend `data/generate.py` (keep seed 42 and the existing CSVs unchanged). Write new files to `data/csv/engine/` and counts to `data/csv/engine/_counts.json`.
- One bulk load: extend `scripts/load/map_and_load.py` for RC objects (upsert by `View_Key__c`) and `scripts/data360/ingest.py` for Data 360 feeds (Ingestion API).
- Reuse existing objects and keys: `Account`, `Agency_Relationship__c`, `Insertion_Order__c` (orders), `Flight__c` (line items), `Delivery_Daily__c`, `Invoice__c`, `Payment__c`, `Programmatic_Deal__c`, `Agent_Run_Log__c`. Add fields rather than new objects where possible.
- **Seeds.** Keep the five buyer seeds as they are in RC and in `supabase/migrations/20261211_buyer_identity.sql`: Brightside Insurance, Bluepeak Holdings (agency), Bluepeak Media, Bluepeak Social, Capricorn Coffee (direct client).
  - Mismatch to resolve: in the current `data/csv/accounts.csv`, Bluepeak Media and Bluepeak Social are **agencies** under Bluepeak Holdings, and Brightside is "Brightside Insurance". The Page shows them as advertisers and uses "Brightside / Solar". Keep existing roles; do not rename.
  - Capricorn Coffee is a buyer seed but is not in `accounts.csv`. Look it up in RC by name; add it to the generator only if it is missing.
- Never copy CRM records into `view-af`. RC data reaches Data 360 over the existing connection. Feed files (delivery, measurement, avails, conversions) go to Data 360 directly. Feed storage (Supabase Storage or S3) is Raghu's choice.
- Generator self-check: row counts match this file, keys join across files, totals equal quantity x rate from the rate card.

## System of record (RC, `view-rc`): 20 tables, 3,981 rows
| # | Table | Rows | Key fields | Distribution | Existing object / action |
|---|---|---|---|---|---|
| 1 | Account (agencies, advertisers) | 52 | AccountKey, Type, ParentKey, CreditLimit, Terms | 8 agencies, 44 advertisers; about 60% of revenue agency-booked; includes the seeds | `Account` (existing, 30 rows; add 22) |
| 2 | Brand | 70 | BrandKey, AccountKey, Category, SafetyTier | 1 to 3 per advertiser; 10 categories | new object or `Account` record type Brand (existing 4) |
| 3 | Product and format | 14 | ProductCode, Format, Unit, Language, Spec | 4 CTV, 3 in-app, 3 web, 2 web video/other, 2 sponsorship | `Product2` (existing 22; map, do not duplicate) |
| 4 | Rate card | 168 | ProductCode, Tier, Period, ListRate, MaxDiscount | 14 x 3 tiers x 4 quarters; CPM 72%, flat 12%, CPA/CPI 10%, CPC 6% | `View_Rate_Card__mdt` / PricebookEntry (existing) |
| 5 | Opportunity | 300 | OppKey, AccountKey, Stage, Amount, DealType, CloseDate | 150 won, 110 lost, 40 open | `Opportunity` (existing 60) |
| 6 | Quote | 420 | QuoteKey, OppKey, ListTotal, NetTotal, DiscountPct | about 1.4 per opportunity; discount mostly 0 to 20% | `Quote` (existing 60) |
| 7 | Order | 150 | OrderKey, AccountKey, DealType, Flight, Commission | 58 scatter, 30 PMP, 27 PG, 20 upfront, 15 political | `Insertion_Order__c` (existing 20) |
| 8 | Campaign (ad campaign) | 150 | CampaignKey, OrderKey, Goal, KPI, Objective | one per order; 40% awareness, 35% consideration, 25% conversion | new `View_Campaign__c`; do not reuse `Campaign` (marketing) |
| 9 | Order item (line item) | 600 | LineKey, OrderKey, ProductCode, PricingModel, GoalQty, Rate, Flight | about 4 per order; 35-day average flight; 35% Telugu or bilingual | `Flight__c` (existing 27) |
| 10 | Deal (PG and PMP) | 57 | DealKey, Type, Floor, PartnerSSP, Guaranteed | 27 PG, 30 PMP | `Programmatic_Deal__c` (existing 12) |
| 11 | Commitment and goal (upfront) | 20 | CommitKey, AccountKey, CommitAmount, Period, AttainmentPct | attainment 70 to 115% | new `View_Commitment__c` |
| 12 | Creative | 900 | CreativeKey, LineKey, Language, Length, SpecStatus, ApprovalStatus | 35% Telugu; 12% fail spec first upload; 4% brand-safety review | new `View_Creative__c` |
| 13 | Political ad record | 42 | RecordKey, OrderKey, SponsorType, Window, Disclosure, RateCheck | 15 orders; about 10% start with missing disclosure | new `View_PoliticalRecord__c` |
| 14 | Invoice | 440 | InvoiceKey, OrderKey, Gross, Commission, NetDue, DueDate | about 2.9 per order; agency commission 15% on agency-billed (example); 8% disputed | `Invoice__c` (existing 58) |
| 15 | Payment | 400 | PaymentKey, InvoiceKey, Amount, PaidDate | 70% on time, 20% 1 to 30 days late, 7% 31 to 60, 3% over 60 | `Payment__c` (existing 29) |
| 16 | Credit memo and ADU credit | 30 | MemoKey, InvoiceKey, Reason, Amount | discrepancy 55%, makegood 30%, other 15% | new `View_CreditMemo__c` |
| 17 | Makegood | 48 | MakegoodKey, LineKey, ShortfallImps, Remedy, Status | about 8% of lines; 80% in-kind, 20% credit | new `View_Makegood__c` |
| 18 | Rev-share partner and terms | 6 | PartnerKey, SharePct, Basis, SettleDay | share 30 to 50% | `Account` type Partner + new `View_RevShareTerms__c` |
| 19 | Rev-share settlement | 60 | SettlementKey, PartnerKey, Month, Revenue, Payable | 6 x 10 months; 5% disputed | new `View_RevShareSettlement__c` |
| 20 | Quota and territory | 54 | RepKey, Quarter, Quota, Territory | 12 reps x 4 quarters plus 6 territories | Territory2/quota if licensed in the org, else new `View_Quota__c` |

## Operational feeds (Data 360 via Ingestion API): 9 tables, 63,358 rows
| # | Table | Rows | Key fields | Distribution |
|---|---|---|---|---|
| 21 | Placement (inventory) | 36 | PlacementId, Surface, Format, Language | 12 CTV, 12 app, 12 web; 4 Telugu-first |
| 22 | Avail forecast | 25,920 | PlacementId, Daypart, Date, ForecastImps, Booked, Held | 36 x 6 dayparts x 120 days |
| 23a | Audience segment definition | 48 | SegmentId, Definition, ConsentBasis | ages in bands; language and interest first-party only |
| 23b | Audience segment daily size | 5,760 | SegmentId, Date, Size | 48 x 120 |
| 24 | Daily delivery log | 21,000 | LineKey, Date, Expected, Delivered, Completion, AvgFrequency | 62% on pace (95 to 105%), 18% slightly under, 12% materially under, 8% over |
| 25 | Third-party measurement | 2,100 | LineKey, Week, Vendor, ThirdPartyImps, Viewability | 70% of lines measured; gap centered near 4%, tail to 15% |
| 26 | Conversion (daily, aggregated) | 8,400 | CampaignKey, Date, ConversionType, Count, AttributedRevenue | 60 campaigns x 35 days x 4 types; no person-level events |
| 27 | Consent policy rule | 24 | RuleId, Regime, Category, Allowed | CCPA opt-out, COPPA, sensitive categories, political limits |
| 28 | Brand safety rule | 30 | RuleId, Category, Tier, Action | 4 tiers |
| 29 | Event calendar | 40 | EventId, Date, Type, ExpectedLift | elections, budget day, cricket, festivals, awards |

Audience segments are also created as native Data 360 segments in `view-af`; the CSVs are the definitions and sizes only.

## Learning loop (Data 360): 3 tables, 5,744 rows
| # | Table | Rows | Key fields | Notes |
|---|---|---|---|---|
| 30 | Agent decision log | 5,000 | DecisionId, Agent, Topic, Context, Action, Outcome, Timestamp | extend `Agent_Run_Log__c` fields; stream to Data 360. About 450 per plan agent |
| 31 | Playbook statistic | 120 | Agent, Segment, Rule, Lift, Samples | calculated insight, recomputed weekly; no CSV load needed after P0 |
| 32 | Forecast snapshot | 624 | Week, Rep, Commit, BestCase, Actual | 52 weeks x 12 reps |

## Example rows (example data)
| Table | Sample |
|---|---|
| Rate card | CTV impressions, Standard, list $42.00; floor $33.60 (existing replay value) |
| Line item | 2,000,000 CTV impressions at $42.00 CPM = $84,000 list; at $36.00 = $72,000 |
| Daily delivery | LI under pace: expected 35,714, delivered 21,400, pacing 59.9% |
| Third-party | first-party 380,000, third-party 334,400, gap 12.0%, bill on third-party if contract tolerance is 10% |
| Political | candidate, within 45 days of primary, disclosure present, rate above lowest-unit rate, held |
