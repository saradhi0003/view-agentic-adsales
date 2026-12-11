# View Product Catalog Guide

> **Fictitious – for demo.** View is a fictional ad-supported streaming, CTV and digital news publisher. Every policy, role and rule here is invented for an Agentforce demo.

Prices are from the price book **AdSales Rate Card – Always-On 2026** (USD). Each floor is 80% of list. Any quote whose max discount is 15% or more needs approval by **View Discount 15 Plus**. Bundle parents are priced as the sum of their options.

## CTV and streaming
### CTV Impressions (CPM) — ADS_CTV_Impressions
- **Who it's for:** brands and agencies buying reach on streaming TV.
- **Pricing model:** CPM per 1,000 impressions. List $42.00, floor net CPM $33.60, maximum discount 20%.
- **Selling model:** term-based monthly; flights can be split by month (multi-dimensional quoting in CPQ, ramp segments in Revenue Cloud).
- **Bundling:** required in the CTV Always-On Bundle; a default option in the Omnichannel Campaign Bundle.

### Streaming Minutes Overage (Usage) — ADS_Streaming_Minutes_Overage
- **Who it's for:** always-on CTV buyers whose usage goes past the committed amount.
- **Pricing model:** usage per 1,000 minutes, billed monthly. List $3.50, floor $2.80.
- **Bundling:** required in the CTV Always-On Bundle.

### CTV Always-On Bundle — ADS_CTV_ALWAYS_ON_BUNDLE
- **Who it's for:** buyers running CTV all year.
- **Pricing model:** renewable subscription, 12-month term; price is the sum of options.
- **Rules:** required options are CTV Impressions (CPM), Attribution Dashboard License, and Streaming Minutes Overage (Usage).

## Digital display, video, native, audio
### Display Impressions (CPM) — ADS_Display_Impressions
- **Who it's for:** frequency and retargeting alongside CTV. List $12.00, floor $9.60, per 1,000 impressions. Default option in the Omnichannel Campaign Bundle.

### Online Video Impressions (CPM) — ADS_Video_Impressions
- **Who it's for:** short-form video on View's site and apps. List $24.00, floor $19.20. Optional in the Omnichannel Campaign Bundle.

### Native Article Impressions (CPM) — ADS_Native_Impressions
- **Who it's for:** sponsored content in the article feed. List $15.00, floor $12.00. Optional in the Omnichannel Campaign Bundle.

### Podcast Audio Impressions (CPM) — ADS_Podcast_Audio_Impressions
- **Who it's for:** audio reach with host-style spots. List $20.00, floor $16.00. Optional in the Omnichannel Campaign Bundle.

### Linear :30 Spots — ADS_Linear_Spots
- **Who it's for:** buyers adding linear TV spots. List $1,800.00 per spot, floor $1,440.00.

## Sponsorships
### Homepage Takeover (per day) — ADS_Homepage_Takeover
- **Who it's for:** launch moments that need the homepage for whole days.
- **Pricing model:** block price by number of days. List $12,000.00 per day, floor $9,600.00.

| Days | Price per day |
|---|---|
| 1–2 | $12,000 |
| 3–6 | $10,000 |
| 7 or more | $8,000 |

- **Bundling:** optional in the Omnichannel Campaign Bundle.

### Newsletter Sponsorship (per send) — ADS_Newsletter_Sponsorship
- **Who it's for:** sponsorship of a newsletter send. List $2,500.00 per send, floor $2,000.00. Optional in the Omnichannel Campaign Bundle.

### Tentpole Sponsorship (MDQ by month) — ADS_Tentpole_Sponsorship_MDQ
- **Who it's for:** sponsorship of big scheduled events, priced by month.
- **Pricing model:** fixed-price subscription by month, 12-month term, billed monthly. List $25,000.00, floor $20,000.00.
- **Bundling:** optional in the Election Season Package.

## Data, measurement and services
### Attribution Dashboard License — ADS_Attribution_Dashboard_License
- **Who it's for:** buyers who want ongoing attribution reporting.
- **Pricing model:** renewable subscription per month, 12-month term. List $1,500.00, floor $1,200.00.
- **Bundling:** required in the CTV Always-On Bundle and in the Data and Insights Bundle.

### First-Party Audience Segment Fee (CPM) — ADS_Audience_Data_Segment
- **Who it's for:** targeting with View's first-party audiences. List $3.00, floor $2.40, per 1,000 impressions. In the Data and Insights Bundle and optional in the Omnichannel Campaign Bundle.

### Third-Party Measurement Add-on (CPM) — ADS_Measurement_Addon
- **Who it's for:** independent measurement. List $0.50, floor $0.40, per 1,000 impressions. In the Data and Insights Bundle and optional in the Omnichannel Campaign Bundle.

### Brand Safety Add-on (CPM) — ADS_Brand_Safety_Addon
- **Who it's for:** buyers who need brand-safety controls. List $0.40, floor $0.32, per 1,000 impressions. **Required** option in the Omnichannel Campaign Bundle.

### Brand Lift Study — ADS_Brand_Lift_Study
- **Who it's for:** awareness campaigns that need a lift measurement. Block priced by impressions band. List $8,000.00, floor $6,400.00. Optional in the Election Season Package.

### Creative Production Package — ADS_Creative_Production
- **Who it's for:** buyers who need View to produce creative. List $5,000.00, floor $4,000.00, one-time.

## Programmatic
### Private Marketplace Deal Access (floor CPM) — ADS_PMP_Deal_Access
- **Who it's for:** buyers bidding in a private auction. List $18.00, floor $14.40. Recorded as a Programmatic Deal of type PMP with a floor CPM.

### Programmatic Guaranteed Deal (CPM) — ADS_PG_Deal
- **Who it's for:** buyers who want guaranteed programmatic impressions at a fixed CPM. List $28.00, floor $22.40. Recorded as a Programmatic Deal of type Programmatic Guaranteed with a fixed CPM.

## Packages
### Omnichannel Campaign Bundle (10 options) — ADS_Omnichannel_Campaign_Bundle
- **Who it's for:** multi-format campaigns. One-time; price is the sum of options.
- **Options:** CTV, Display (both default), Online Video, Native, Podcast Audio, Newsletter Sponsorship, Homepage Takeover, First-Party Audience Segment, Third-Party Measurement; Brand Safety Add-on is required.

### Data and Insights Bundle — ADS_Data_Insights_Bundle_NEW
- **Who it's for:** buyers who want measurement and audience data together.
- **Pricing model:** renewable subscription, 12-month term; sum of options.
- **Options:** Attribution Dashboard License (required), First-Party Audience Segment Fee (CPM), Third-Party Measurement Add-on (CPM).

### Election Season Package — ADS_Election_Season_Package_NEW
- **Who it's for:** political and issue campaigns in election periods. One-time nested bundle.
- **Rules:** **requires the Data and Insights Bundle**, which includes the Attribution Dashboard License. It also contains the Omnichannel Campaign Bundle (required), and optionally Tentpole Sponsorship (MDQ by month) and Brand Lift Study.
- **Policy:** political ad verification must be complete before the IO is activated.

## Which products are term-based and which are one-time?
CTV Impressions (CPM) is term-based monthly. The packages and Homepage Takeover are one-time. Subscriptions (Tentpole Sponsorship, Attribution Dashboard License, CTV Always-On Bundle, Data and Insights Bundle) carry terms as listed above.
