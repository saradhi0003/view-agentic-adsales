# Revenue Cloud mapping for the same slice

Deploy `force-app/main` only. Do not deploy `force-app/cpq`. The machine-readable table is `cpq/slice/revenue_cloud_mapping.yaml`. `python3 scripts/revenue/apply_slice.py` prints it and does not call a Connect API. Product Catalog Management and Salesforce Pricing paths change by release. Endpoints below are to-verify before anyone scripts them.

| CPQ slice | Revenue Cloud equivalent | How to do it in Phase 1 |
|---|---|---|
| CTV product, monthly MDQ | Product selling model with a monthly term, plus ramp segments on the quote for each flight month | Create the selling model in Product Catalog Management. On the quote, add one ramp segment per month of the flight. |
| Nested bundle (package contains insights bundle, which contains the dashboard) | `ProductRelatedComponent` rows. The child product is itself a bundle. Relationship type Bundle. | Create the two bundle products, then a component from the package to the insights bundle, then a component from the insights bundle to the dashboard license. Mark the components required. |
| Homepage takeover block prices | Price adjustment schedule with the same three tiers, or a volume tier element in a pricing procedure | Enter 1–2 at 12000, 3–6 at 10000, 7+ at 8000. |
| Floor price rule (discount capped at 20 percent) | Pricing procedure element that calls `ViewPricingService`, plus the floor already stored on `PricebookEntry.Floor_Price__c` | The Apex class deploys with `main`. Whether a pricing procedure can invoke Apex is to-verify. Until that is confirmed, the procedure should refuse a unit price under the floor field. |
| Approval at 15 percent | Approval submission, or a record-triggered flow that creates a deal-desk task | Same rule as CPQ: do not auto-accept. |
| Required nested option | Configurator constraint: Election Season Package requires Data and Insights Bundle | Create the constraint rule in the configurator. The metadata type is to-verify. |

`ViewPricingService`, `ViewRateCardLookup`, and `ViewPacingService` are in `force-app/main`, so this org gets the same math as the CPQ org without any `SBQQ__` field.
