# P4 See: RevOps Forecast + Executive Brief

**Agent:** `View_Ops_Agent`, topics RevOps Forecast and Executive Brief. **Effort:** about 4 working days (rough).

## Metadata
- Forecast: calculated insight `View_Forecast` over Opportunity, Quota, ForecastSnapshot; flow writes suggested forecast category for the rep to accept. Reuse `ViewPredictService` where it fits.
- Booked to delivered to billed reconciliation as a calculated insight.
- Executive Brief: scheduled flow Mondays; Prompt Builder template composes bookings vs plan, pacing risk, discount leakage, cash, forecast delta from calculated insights. On-demand question uses the same data. Exception alerts only when a threshold trips.
- No writes to RC from the Executive Brief.
- Dashboards: Tableau Next or CRM Analytics, Raghu's choice.

## Acceptance tests (once at end)
- Forecast explanation cites pipeline, bookings and delivery.
- Monday brief lists the top items and links to owners; no numbers computed by the model.
- Replay suites pass, including ops brief cases.
