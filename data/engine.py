# Engine mock data for the View agentic revenue engine (P0). All data is fictional example data.
# Spec: specs/mock-data.md. Writes 33 CSVs to data/csv/engine/ plus _counts.json.
# Uses its own Random(42) so the original CSVs written by generate.py stay byte-identical.
from __future__ import annotations

import csv
import datetime as dt
import json
import random
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BASE = ROOT / "csv"
OUT = BASE / "engine"
D = dt.date
TODAY = D(2026, 12, 6)          # same "today" as generate.py
FWD_START = D(2026, 12, 7)      # forward avails start the day after
HIST_START = TODAY - dt.timedelta(days=119)  # 120 days of history for segment sizes

# Expected counts from specs/mock-data.md (audience table split into 23a/23b, so 33 files).
EXPECTED = {
    "accounts.csv": 52, "brands.csv": 70, "products.csv": 14, "rate_card.csv": 168,
    "opportunities.csv": 300, "quotes.csv": 420, "orders.csv": 150, "campaigns.csv": 150,
    "line_items.csv": 600, "deals.csv": 57, "commitments.csv": 20, "creatives.csv": 900,
    "political_records.csv": 42, "invoices.csv": 440, "payments.csv": 400, "credit_memos.csv": 30,
    "makegoods.csv": 48, "revshare_terms.csv": 6, "revshare_settlements.csv": 60, "quotas.csv": 54,
    "placements.csv": 36, "avail_forecast.csv": 25920, "segments.csv": 48, "segment_sizes.csv": 5760,
    "delivery_log.csv": 21000, "measurement.csv": 2100, "conversions.csv": 8400,
    "consent_rules.csv": 24, "brand_safety_rules.csv": 30, "events.csv": 40,
    "decision_log.csv": 5000, "playbook_stats.csv": 120, "forecast_snapshots.csv": 624,
}
GROUPS = {
    "system_of_record": list(EXPECTED)[:20],
    "operational_feeds": list(EXPECTED)[20:30],
    "learning_loop": list(EXPECTED)[30:],
}


def read(name: str) -> list[dict]:
    with (BASE / name).open(newline="", encoding="utf-8") as fh:
        return list(csv.DictReader(fh))


def money(x: float) -> float:
    return round(x + 0.0, 2)


def line_total(model: str, qty: int, rate: float) -> float:
    """List or net total for one line. CPM is priced per 1,000 units; other models per unit."""
    return money(qty / 1000 * rate) if model == "CPM" else money(qty * rate)


def build() -> dict[str, list[dict]]:
    rng = random.Random(42)
    T: dict[str, list[dict]] = {}

    base_acc = read("accounts.csv")
    base_opp = read("opportunities.csv")
    base_quotes = read("quotes.csv")
    base_orders = read("orders_ios.csv")
    base_flights = read("flights.csv")
    base_deals = read("programmatic_deals.csv")
    base_inv = read("invoices.csv")
    base_pay = read("payments.csv")

    # ---------------- 1. Accounts: existing 30 kept as-is, add 22 ----------------
    accounts = [dict(AccountKey=a["AccountKey"], Name=a["Name"], Type=a["Type"], ParentKey=a["ParentKey"],
                     AgencyKey=a["AgencyKey"], Industry=a["Industry"], OwnerKey=a["OwnerKey"],
                     CreditLimit="", Terms="", IsSeed="", Source="existing") for a in base_acc]
    seeds = {"Brightside Insurance", "Bluepeak Holdings", "Bluepeak Media", "Bluepeak Social"}
    for a in accounts:
        a["IsSeed"] = "true" if a["Name"] in seeds else "false"
        a["Terms"] = "Net 60" if a["Type"] in ("Agency", "Holding Company") else "Net 30"
        a["CreditLimit"] = {"Holding Company": 2500000, "Agency": 1500000, "Advertiser": 750000,
                            "Brand": 400000}.get(a["Type"], 250000)
    agencies = [a["AccountKey"] for a in accounts if a["Type"] == "Agency"]
    new_adv = ["Capricorn Coffee", "Godavari Silks", "Charminar Foods", "Krishna Motors", "Deccan Telecom",
               "Lotus Pharma", "Monsoon Travels", "Pearl City Realty", "Saffron Restaurants", "Tank Bund Fitness",
               "Hitech Learning", "Golconda Jewels", "Banjara Fashion", "Coastal Cement", "Nizam Spices",
               "Vizag Ports Logistics"]
    new_ind = ["CPG", "Retail", "CPG", "Automotive", "Telecom", "Healthcare", "Travel", "Real Estate",
               "Retail", "Healthcare", "Education", "Retail", "Retail", "Industrial", "CPG", "Transportation"]
    for j, (n, ind) in enumerate(zip(new_adv, new_ind)):
        direct = n == "Capricorn Coffee" or j % 3 == 2
        accounts.append(dict(AccountKey=f"A{31 + j:03d}", Name=n, Type="Advertiser", ParentKey="",
                             AgencyKey="" if direct else agencies[j % len(agencies)], Industry=ind,
                             OwnerKey=["U001", "U002", "U003", "U004"][j % 4], CreditLimit=500000,
                             Terms="Net 30", IsSeed="true" if n == "Capricorn Coffee" else "false", Source="engine"))
    partners = ["StreamNest (CTV app partner)", "Telugu Talkies OTT", "NewsWire Syndicate", "PlayBox Games",
                "CityPulse Local", "SoundBay Podcasts"]
    for j, n in enumerate(partners):
        accounts.append(dict(AccountKey=f"A{47 + j:03d}", Name=n, Type="Rev-Share Partner", ParentKey="",
                             AgencyKey="", Industry="Media", OwnerKey="U012", CreditLimit=0, Terms="Net 45",
                             IsSeed="false", Source="engine"))
    T["accounts.csv"] = accounts
    acc_by = {a["AccountKey"]: a for a in accounts}
    advertisers = [a for a in accounts if a["Type"] in ("Advertiser", "Brand")]

    # ---------------- 2. Brands: 70 ----------------
    cats = ["Automotive", "Financial Services", "CPG", "Retail", "Telecom", "Travel", "Healthcare",
            "Education", "Media & Entertainment", "Real Estate"]
    brands = []
    adv_only = [a for a in accounts if a["Type"] == "Advertiser"]
    per = [1] * len(adv_only)
    i = 0
    while sum(per) < 70:
        if per[i % len(per)] < 3:
            per[i % len(per)] += 1
        i += 7
    for a, k in zip(adv_only, per):
        for b in range(k):
            brands.append(dict(BrandKey=f"BR{len(brands) + 1:03d}", AccountKey=a["AccountKey"],
                               Name=f"{a['Name']} {['Core', 'Plus', 'Select'][b]}",
                               Category=cats[(len(brands) + b) % 10],
                               SafetyTier=rng.choice([1, 1, 2, 2, 2, 3, 4])))
    T["brands.csv"] = brands

    # ---------------- 3. Products: 14 (map to existing ADS_ codes, no duplicates) ----------------
    P = [  # code, name, format, surface, unit, language, maps_to, base_rate, models by tier (Std, Prem, Vol)
        ("VW_CTV_PREROLL", "CTV pre-roll :15/:30", "CTV", "CTV", "impression", "English", "ADS_CTV_Impressions", 42.00, ("CPM",) * 3),
        ("VW_CTV_MIDROLL", "CTV mid-roll :30", "CTV", "CTV", "impression", "English", "ADS_CTV_Impressions", 46.00, ("CPM",) * 3),
        ("VW_CTV_TELUGU", "CTV Telugu originals pre-roll", "CTV", "CTV", "impression", "Telugu", "ADS_CTV_Impressions", 38.00, ("CPM",) * 3),
        ("VW_CTV_PAUSE", "CTV pause ad", "CTV", "CTV", "impression", "Bilingual", "ADS_CTV_Impressions", 30.00, ("CPM",) * 3),
        ("VW_APP_DISPLAY", "In-app display 320x50/300x250", "Display", "App", "impression", "Bilingual", "ADS_Display_Impressions", 12.00, ("CPM",) * 3),
        ("VW_APP_VIDEO", "In-app rewarded video", "Video", "App", "impression", "Bilingual", "ADS_Video_Impressions", 24.00, ("CPM",) * 3),
        ("VW_APP_INSTALL", "In-app install campaign", "Display", "App", "install", "Bilingual", "ADS_Display_Impressions", 2.40, ("CPI", "CPI", "CPI")),
        ("VW_WEB_DISPLAY", "Web display standard IAB", "Display", "Web", "impression", "English", "ADS_Display_Impressions", 10.00, ("CPM",) * 3),
        ("VW_WEB_NATIVE", "Web native article", "Native", "Web", "click", "English", "ADS_Native_Impressions", 0.85, ("CPC", "CPC", "CPC")),
        ("VW_WEB_LEADGEN", "Web lead-gen native", "Native", "Web", "lead", "Telugu", "ADS_Native_Impressions", 15.00, ("CPA", "CPM", "CPM")),
        ("VW_WEB_VIDEO", "Web outstream video", "Video", "Web", "impression", "English", "ADS_Video_Impressions", 22.00, ("CPM",) * 3),
        ("VW_PODCAST", "Podcast audio insertion", "Audio", "Other", "impression", "Telugu", "ADS_Podcast_Audio_Impressions", 20.00, ("CPM",) * 3),
        ("VW_SPON_HOMEPAGE", "Homepage takeover (per day)", "Sponsorship", "Web", "day", "Bilingual", "ADS_Homepage_Takeover", 12000.00, ("Flat",) * 3),
        ("VW_SPON_NEWSLETTER", "Newsletter sponsorship (per send)", "Sponsorship", "Web", "send", "Bilingual", "ADS_Newsletter_Sponsorship", 2500.00, ("Flat", "Flat", "CPM")),
    ]
    T["products.csv"] = [dict(ProductCode=p[0], Name=p[1], Format=p[2], Surface=p[3], Unit=p[4], Language=p[5],
                              MapsToProductCode=p[6], Spec="Example spec v1") for p in P]

    # ---------------- 4. Rate card: 14 x 3 tiers x 4 quarters = 168 ----------------
    tiers = [("Standard", 1.00, 20), ("Premium", 1.15, 15), ("Volume", 0.90, 25)]
    season = {"2026-Q1": 0.95, "2026-Q2": 1.00, "2026-Q3": 1.00, "2026-Q4": 1.10}
    rate_card = []
    rate = {}
    for p in P:
        for ti, (tier, mult, maxd) in enumerate(tiers):
            model = p[8][ti]
            base_rate = p[7] if model != "CPM" or p[8][0] == "CPM" else 6.50  # newsletter CPM per 1k opens
            for q, s in season.items():
                lr = base_rate * mult * (1 if tier == "Standard" else s)
                lr = round(lr, 2)
                fl = round(lr * (1 - maxd / 100), 2)
                rate[(p[0], tier, q)] = (model, lr, maxd, fl)
                rate_card.append(dict(RateKey=f"{p[0]}-{tier[:3].upper()}-{q}", ProductCode=p[0], Tier=tier, Period=q,
                                      PricingModel=model, ListRate=lr, MaxDiscountPct=maxd, FloorRate=fl))
    T["rate_card.csv"] = rate_card

    # ---------------- 5. Opportunities: 300 (150 won, 110 lost, 40 open) ----------------
    def bucket(stage: str) -> str:
        return "won" if stage == "Closed Won" else "lost" if stage == "Closed Lost" else "open"
    opps = [dict(OppKey=o["OpportunityKey"], AccountKey=o["AccountKey"], AgencyKey=o["AgencyKey"], OwnerKey=o["OwnerKey"],
                 Stage=o["StageName"], Amount=o["Amount"], DealType="", CloseDate=o["CloseDate"], Source="existing")
            for o in base_opp]
    have = {"won": 0, "lost": 0, "open": 0}
    for o in opps:
        have[bucket(o["Stage"])] += 1
    need = ["Closed Won"] * (150 - have["won"]) + ["Closed Lost"] * (110 - have["lost"]) + \
        [rng.choice(["Prospecting", "Discovery", "Proposal", "Negotiation"]) for _ in range(40 - have["open"])]
    rng.shuffle(need)
    buyer_pool = [a for a in advertisers if a["AccountKey"] not in ("A001", "A002")]
    for n, st in enumerate(need, start=61):
        a = rng.choice(buyer_pool)
        close = D(2026, 1, 1) + dt.timedelta(days=rng.randint(0, 330)) if st != "Prospecting" else D(2027, 1, 15) + dt.timedelta(days=rng.randint(0, 60))
        if bucket(st) == "open":
            close = D(2026, 12, 15) + dt.timedelta(days=rng.randint(0, 75))
        opps.append(dict(OppKey=f"O{n:03d}", AccountKey=a["AccountKey"], AgencyKey=a["AgencyKey"], OwnerKey=a["OwnerKey"],
                         Stage=st, Amount="", DealType="", CloseDate=close.isoformat(), Source="engine"))
    T["opportunities.csv"] = opps

    # ---------------- 7. Orders: 150 (one per won opp) with deal-type mix ----------------
    deal_types = ["Scatter"] * 58 + ["PMP"] * 30 + ["PG"] * 27 + ["Upfront"] * 20 + ["Political"] * 15
    rng.shuffle(deal_types)
    won = [o for o in opps if o["Stage"] == "Closed Won"]
    base_order_by_opp = {o["OpportunityKey"]: o for o in base_orders}
    orders = []
    for idx, (o, dtp) in enumerate(zip(won, deal_types)):
        o["DealType"] = dtp
        if o["OppKey"] in base_order_by_opp:
            bo = base_order_by_opp[o["OppKey"]]
            ok, start, end = bo["OrderKey"], D.fromisoformat(bo["EffectiveDate"]), D.fromisoformat(bo["EndDate"])
            bill = bo["BillToAccountKey"]
            src = "existing"
        else:
            ok = f"IO{int(o['OppKey'][1:]):03d}"
            start = D(2026, 1, 5) + dt.timedelta(days=rng.randint(0, 260))
            end = start + dt.timedelta(days=49)
            bill = o["AgencyKey"] or o["AccountKey"]
            src = "engine"
        agency_billed = bill != o["AccountKey"]
        orders.append(dict(OrderKey=ok, OppKey=o["OppKey"], AccountKey=o["AccountKey"], BillToAccountKey=bill,
                           DealType=dtp, FlightStart=start.isoformat(), FlightEnd=end.isoformat(),
                           CommissionPct=15 if agency_billed else 0, Amount="", Source=src))
    for o in opps:
        if o["Stage"] in ("Closed Won",) or o["DealType"]:
            continue
        o["DealType"] = rng.choice(["Scatter", "Scatter", "PMP", "PG", "Upfront"])
    T["orders.csv"] = orders
    order_by = {o["OrderKey"]: o for o in orders}

    # ---------------- 8. Campaigns: one per order ----------------
    goals = ["Awareness"] * 60 + ["Consideration"] * 52 + ["Conversion"] * 38
    rng.shuffle(goals)
    kpi = {"Awareness": "Reach", "Consideration": "Completed views", "Conversion": "Conversions"}
    campaigns = [dict(CampaignKey=f"CMP{n:03d}", OrderKey=o["OrderKey"], Goal=g, KPI=kpi[g],
                      Objective=f"{g} for {acc_by[o['AccountKey']]['Name']}")
                 for n, (o, g) in enumerate(zip(orders, goals), start=1)]
    T["campaigns.csv"] = campaigns

    # ---------------- 9. Line items: 600 (existing 27 flights + 573 new) ----------------
    def quarter(d: D) -> str:
        return f"{d.year}-Q{(d.month - 1) // 3 + 1}"

    def map_code(ads: str) -> str:
        return {"ADS_CTV_Impressions": "VW_CTV_PREROLL", "ADS_Display_Impressions": "VW_WEB_DISPLAY",
                "ADS_Video_Impressions": "VW_WEB_VIDEO", "ADS_Native_Impressions": "VW_WEB_NATIVE",
                "ADS_Podcast_Audio_Impressions": "VW_PODCAST", "ADS_PG_Deal": "VW_CTV_PREROLL",
                "ADS_PMP_Deal_Access": "VW_WEB_DISPLAY"}.get(ads, "VW_WEB_DISPLAY")
    lines = []
    for f in base_flights:
        s, e = D.fromisoformat(f["StartDate"]), D.fromisoformat(f["EndDate"])
        lines.append(dict(LineKey=f["FlightKey"], OrderKey=f["OrderKey"], ProductCode=map_code(f["ProductCode"]),
                          Tier="Standard", PricingModel="CPM", GoalQty=int(f["GoalImpressions"]),
                          GoalImpressions=int(f["GoalImpressions"]), ListRate="", Rate=float(f["NetCPM"]),
                          DiscountPct="", Language="English", FlightStart=s.isoformat(), FlightEnd=e.isoformat(),
                          LineTotal=line_total("CPM", int(f["GoalImpressions"]), float(f["NetCPM"])), Source="existing"))
    new_orders = [o for o in orders if o["Source"] == "engine"]
    n_new = 600 - len(lines)
    per_order = [4] * len(new_orders)
    extra = n_new - sum(per_order)
    for k in range(extra):
        per_order[(k * 7) % len(per_order)] += 1
    # Paired durations keep the average flight at exactly 35 days and the delivery log at 21,000 rows.
    durations = []
    while len(durations) < n_new - 1:
        d = rng.randint(0, 14)
        durations += [35 + d, 35 - d]
    durations = durations[: n_new - 1] + [35]
    if len(durations) % 2 == 0 and n_new % 2 == 0:
        pass
    rng.shuffle(durations)
    # Ensure an exact average even if the cut split a pair.
    gap = 35 * n_new - sum(durations)
    durations[-1] += gap
    by_surface = {"CTV": [p for p in P if p[3] == "CTV"], "App": [p for p in P if p[3] == "App"],
                  "Web": [p for p in P if p[3] == "Web"], "Other": [p for p in P if p[3] == "Other"]}
    di = 0
    ln = 28
    for o, k in zip(new_orders, per_order):
        o_start = D.fromisoformat(o["FlightStart"])
        for _ in range(k):
            dur = durations[di]; di += 1
            surf = rng.choices(["CTV", "App", "Web", "Other"], weights=[40, 25, 30, 5])[0]
            p = rng.choice(by_surface[surf])
            if o["DealType"] == "Political" and p[2] == "Sponsorship":
                p = P[0]
            tier = rng.choices(["Standard", "Premium", "Volume"], weights=[55, 25, 20])[0]
            start = o_start + dt.timedelta(days=rng.randint(0, 14))
            end = start + dt.timedelta(days=dur - 1)
            if end > TODAY:
                end = TODAY
                start = end - dt.timedelta(days=dur - 1)
            model, lr, maxd, _fl = rate[(p[0], tier, quarter(start))]
            disc = rng.choice([0, 0, 5, 5, 10, 10, 15, 20, 25])
            disc = min(disc, maxd)
            r = round(lr * (1 - disc / 100), 2)
            if model == "CPM":
                qty = rng.choice([500, 750, 1000, 1500, 2000, 3000, 5000]) * 1000
                imps = qty
            elif model == "Flat":
                qty = max(1, dur // rng.choice([7, 10, 14]))
                imps = qty * 150000
            elif model == "CPC":
                qty = rng.choice([20000, 40000, 60000])
                imps = qty * 400
            else:  # CPA / CPI
                qty = rng.choice([2000, 4000, 8000])
                imps = qty * 300
            # About 35% of lines run Telugu or bilingual creative; Telugu-only products always do.
            lang = "Telugu" if p[5] == "Telugu" else ("Bilingual" if rng.random() < 0.22 else "English")
            lines.append(dict(LineKey=f"FL{ln:04d}", OrderKey=o["OrderKey"], ProductCode=p[0], Tier=tier,
                              PricingModel=model, GoalQty=qty, GoalImpressions=imps, ListRate=lr, Rate=r,
                              DiscountPct=disc, Language=lang, FlightStart=start.isoformat(), FlightEnd=end.isoformat(),
                              LineTotal=line_total(model, qty, r), Source="engine"))
            ln += 1
    T["line_items.csv"] = lines
    for o in orders:
        o["Amount"] = money(sum(l["LineTotal"] for l in lines if l["OrderKey"] == o["OrderKey"]))
    amount_by_opp = {o["OppKey"]: o["Amount"] for o in orders}
    for o in opps:
        if o["Source"] == "engine":
            o["Amount"] = amount_by_opp.get(o["OppKey"]) or money(rng.choice([25, 40, 60, 90, 150, 240]) * 1000)

    # ---------------- 6. Quotes: 420 (about 1.4 per opportunity) ----------------
    quotes = []
    for q in base_quotes:
        quotes.append(dict(QuoteKey=q["QuoteKey"], OppKey=q["OpportunityKey"], ListTotal="", NetTotal=q["NetAmount"],
                           DiscountPct=q["MaxLineDiscountPct"], Primary="true", Status=q["Status"], Source="existing"))
    new_opps = [o for o in opps if o["Source"] == "engine"]
    extra_q = 420 - len(quotes) - len(new_opps)
    extra_for = set(rng.sample(range(len(new_opps)), extra_q))
    qn = 61
    for i2, o in enumerate(new_opps):
        versions = 2 if i2 in extra_for else 1
        net_final = float(o["Amount"])
        for v in range(versions):
            disc = rng.choices([0, 5, 8, 10, 12, 15, 18, 20, 25], weights=[18, 16, 12, 16, 10, 12, 7, 6, 3])[0]
            if v < versions - 1:
                disc = min(disc + 5, 30)
            lt = money(net_final / (1 - disc / 100)) if disc else net_final
            primary = v == versions - 1
            st = {"Closed Won": "Accepted", "Closed Lost": "Rejected"}.get(o["Stage"], "Draft") if primary else "Superseded"
            quotes.append(dict(QuoteKey=f"Q{qn:03d}", OppKey=o["OppKey"], ListTotal=lt,
                               NetTotal=money(lt * (1 - disc / 100)), DiscountPct=disc,
                               Primary="true" if primary else "false", Status=st, Source="engine"))
            qn += 1
    T["quotes.csv"] = quotes

    # ---------------- 10. Deals: 57 (27 PG, 30 PMP) ----------------
    deals = [dict(DealKey=d["DealKey"], Type="PG" if d["DealType"].startswith("Programmatic") else "PMP",
                  OrderKey="", Floor=d["FloorCPM"] or d["FixedCPM"], PartnerSSP="Pixel Exchange",
                  Guaranteed="true" if d["DealType"].startswith("Programmatic") else "false", Source="existing")
             for d in base_deals]
    pg_need = 27 - sum(1 for d in deals if d["Type"] == "PG")
    pmp_need = 30 - sum(1 for d in deals if d["Type"] == "PMP")
    pg_orders = [o for o in orders if o["DealType"] == "PG"]
    pmp_orders = [o for o in orders if o["DealType"] == "PMP"]
    dn = 13
    for typ, need_n, pool in (("PG", pg_need, pg_orders), ("PMP", pmp_need, pmp_orders)):
        for j in range(need_n):
            o = pool[j % len(pool)] if pool else None
            deals.append(dict(DealKey=f"DL{dn:03d}", Type=typ, OrderKey=o["OrderKey"] if o else "",
                              Floor=rng.choice([26, 28, 30, 32]) if typ == "PG" else rng.choice([14, 16, 18, 22]),
                              PartnerSSP=rng.choice(["Pixel Exchange", "Pixel Exchange", "Bidwise SSP Connect"]),
                              Guaranteed="true" if typ == "PG" else "false", Source="engine"))
            dn += 1
    T["deals.csv"] = deals

    # ---------------- 11. Commitments: 20 upfront ----------------
    upfront = [o for o in orders if o["DealType"] == "Upfront"]
    T["commitments.csv"] = [dict(CommitKey=f"CM{n:03d}", AccountKey=o["AccountKey"], OrderKey=o["OrderKey"],
                                 CommitAmount=money(round(float(o["Amount"]) * rng.uniform(1.0, 1.4), -3)),
                                 Period="2026", AttainmentPct=round(rng.uniform(70, 115), 1))
                            for n, o in enumerate(upfront, start=1)]

    # ---------------- 12. Creatives: 900 ----------------
    creatives = []
    weights = [1] * len(lines)
    for k in range(900 - len(lines)):
        weights[(k * 11) % len(lines)] += 1
    fail_idx = set(rng.sample(range(900), 108))      # 12% fail spec first upload
    safety_idx = set(rng.sample(range(900), 36))      # 4% brand-safety review
    telugu_idx = set(rng.sample(range(900), 315))     # 35% Telugu
    ci = 0
    for l, k in zip(lines, weights):
        for _ in range(k):
            fmt = next(p for p in P if p[0] == l["ProductCode"])[2]
            length = rng.choice([15, 30]) if fmt in ("CTV", "Video") else (rng.choice([30, 60]) if fmt == "Audio" else 0)
            creatives.append(dict(CreativeKey=f"CR{ci + 1:04d}", LineKey=l["LineKey"],
                                  Language="Telugu" if ci in telugu_idx else rng.choice(["English", "English", "Bilingual"]),
                                  LengthSec=length, SpecStatus="Failed first upload" if ci in fail_idx else "Passed",
                                  ApprovalStatus="Brand safety review" if ci in safety_idx else ("Resubmitted" if ci in fail_idx else "Approved")))
            ci += 1
    T["creatives.csv"] = creatives

    # ---------------- 13. Political records: 42 over 15 orders ----------------
    pol = [o for o in orders if o["DealType"] == "Political"]
    per_pol = [3] * 12 + [2] * 3
    missing = set(rng.sample(range(42), 4))
    prs = []
    for o, k in zip(pol, per_pol):
        for _ in range(k):
            idx = len(prs)
            prs.append(dict(RecordKey=f"PR{idx + 1:03d}", OrderKey=o["OrderKey"],
                            SponsorType=rng.choice(["Candidate", "Candidate", "Party", "Issue (PAC)"]),
                            Window=rng.choice(["Within 45 days of primary", "Within 60 days of general", "Outside window"]),
                            Disclosure="Missing" if idx in missing else "Present",
                            RateCheck=rng.choice(["At or above lowest unit rate", "At or above lowest unit rate", "Needs review"]),
                            Status="Held" if idx in missing else rng.choice(["Approved", "Approved", "Held"])))
    T["political_records.csv"] = prs

    # ---------------- 14. Invoices: 440 (existing 58 + 382) ----------------
    invoices = []
    for b in base_inv:
        o = order_by.get(b["OrderKey"])
        comm = 15 if o and o["CommissionPct"] else 0
        gross = float(b["Amount"])
        invoices.append(dict(InvoiceKey=b["InvoiceKey"], OrderKey=b["OrderKey"], Gross=gross,
                             Commission=money(gross * comm / 100), NetDue=money(gross * (1 - comm / 100)),
                             InvoiceDate=b["InvoiceDate"], DueDate=b["DueDate"], Status=b["Status"], Disputed="false",
                             Source="existing"))
    inv_n = 59
    per_inv = [3] * len(new_orders)
    over = sum(per_inv) - 382
    for k in range(over):
        per_inv[(k * 5) % len(per_inv)] -= 1
    for o, k in zip(new_orders, per_inv):
        e = D.fromisoformat(o["FlightEnd"])
        s = D.fromisoformat(o["FlightStart"])
        share = [1 / k] * k
        for j in range(k):
            gross = money(float(o["Amount"]) * share[j])
            idate = min(s + dt.timedelta(days=30 * (j + 1)), TODAY)
            terms = 60 if o["CommissionPct"] else 30
            comm = o["CommissionPct"]
            invoices.append(dict(InvoiceKey=f"INV{inv_n:04d}", OrderKey=o["OrderKey"], Gross=gross,
                                 Commission=money(gross * comm / 100), NetDue=money(gross * (1 - comm / 100)),
                                 InvoiceDate=idate.isoformat(), DueDate=(idate + dt.timedelta(days=terms)).isoformat(),
                                 Status="Open", Disputed="false", Source="engine"))
            inv_n += 1
    disputed = rng.sample([i for i in invoices if i["Source"] == "engine"], 35)  # 8% of 440
    for i3 in disputed:
        i3["Disputed"] = "true"
        i3["Status"] = "Disputed"
    T["invoices.csv"] = invoices

    # ---------------- 15. Payments: 400 (existing 29 + 371) ----------------
    payments = [dict(PaymentKey=p["PaymentKey"], InvoiceKey=p["InvoiceKey"], Amount=p["Amount"], PaidDate=p["PaymentDate"],
                     DaysLate="", Source="existing") for p in base_pay]
    for p in payments:
        inv = next(i for i in invoices if i["InvoiceKey"] == p["InvoiceKey"])
        p["DaysLate"] = max(0, (D.fromisoformat(p["PaidDate"]) - D.fromisoformat(inv["DueDate"])).days)
    # Non-disputed invoices first; a few disputed ones were short-paid after resolution.
    engine_inv = [i for i in invoices if i["Source"] == "engine"]
    paid = ([i for i in engine_inv if i["Disputed"] == "false"] + [i for i in engine_inv if i["Disputed"] == "true"])[:371]
    buckets = ["on_time"] * 260 + ["late_30"] * 74 + ["late_60"] * 26 + ["late_90"] * 11
    rng.shuffle(buckets)
    pn = len(payments) + 1
    for inv, b in zip(paid, buckets):
        late = {"on_time": 0, "late_30": rng.randint(1, 30), "late_60": rng.randint(31, 60), "late_90": rng.randint(61, 95)}[b]
        due = D.fromisoformat(inv["DueDate"])
        pdate = due - dt.timedelta(days=rng.randint(0, 10)) if late == 0 else due + dt.timedelta(days=late)
        payments.append(dict(PaymentKey=f"PAY{pn:04d}", InvoiceKey=inv["InvoiceKey"], Amount=inv["NetDue"],
                             PaidDate=pdate.isoformat(), DaysLate=late, Source="engine"))
        if inv["Disputed"] == "false":
            inv["Status"] = "Paid"
        pn += 1
    for inv in invoices:
        if inv["Source"] == "engine" and inv["Status"] == "Open" and D.fromisoformat(inv["DueDate"]) < TODAY:
            inv["Status"] = "Overdue"
    T["payments.csv"] = payments

    # ---------------- 16. Credit memos: 30 ----------------
    reasons = ["Delivery discrepancy"] * 16 + ["Makegood credit"] * 9 + ["Other"] * 5
    rng.shuffle(reasons)
    memo_inv = rng.sample([i for i in invoices if i["Source"] == "engine"], 30)
    T["credit_memos.csv"] = [dict(MemoKey=f"CMO{n:03d}", InvoiceKey=i["InvoiceKey"], Reason=r,
                                  Amount=money(float(i["Gross"]) * rng.uniform(0.02, 0.12)))
                             for n, (i, r) in enumerate(zip(memo_inv, reasons), start=1)]

    # ---------------- 24. Delivery log: 21,000 (35 days per line on average) + pacing bands ----------------
    pace_band = ["on"] * 372 + ["slight"] * 108 + ["material"] * 72 + ["over"] * 48
    rng.shuffle(pace_band)
    delivery = []
    line_pacing = {}
    for l, band in zip(lines, pace_band):
        s, e = D.fromisoformat(l["FlightStart"]), D.fromisoformat(l["FlightEnd"])
        days = (e - s).days + 1
        if l["Source"] == "existing":
            e = min(e, TODAY)
            s = e - dt.timedelta(days=34)
            days_plan = (D.fromisoformat(l["FlightEnd"]) - D.fromisoformat(l["FlightStart"])).days + 1
            days = 35
        else:
            days_plan = days
        expected = l["GoalImpressions"] / days_plan
        pace = {"on": rng.uniform(0.95, 1.05), "slight": rng.uniform(0.85, 0.949),
                "material": rng.uniform(0.55, 0.849), "over": rng.uniform(1.051, 1.2)}[band]
        line_pacing[l["LineKey"]] = (band, pace)
        fmt = next(p for p in P if p[0] == l["ProductCode"])[2]
        tot_e = tot_d = 0
        for k in range(days):
            d = s + dt.timedelta(days=k)
            dlv = int(expected * pace * rng.uniform(0.97, 1.03))
            tot_e += expected; tot_d += dlv
            delivery.append(dict(LineKey=l["LineKey"], Date=d.isoformat(), Expected=int(round(expected)), Delivered=dlv,
                                 Completion=round(rng.uniform(0.70, 0.95), 3) if fmt in ("CTV", "Video", "Audio") else "",
                                 AvgFrequency=round(rng.uniform(1.2, 4.5), 2)))
        line_pacing[l["LineKey"]] = (band, tot_d / tot_e if tot_e else 1)
    T["delivery_log.csv"] = delivery

    # ---------------- 17. Makegoods: 48 (~8% of lines, mostly materially under) ----------------
    under = [l for l in lines if line_pacing[l["LineKey"]][0] == "material"]
    mg_lines = (under + [l for l in lines if line_pacing[l["LineKey"]][0] == "slight"])[:48]
    remedies = ["In-kind"] * 38 + ["Credit"] * 10
    rng.shuffle(remedies)
    T["makegoods.csv"] = [dict(MakegoodKey=f"MG{n:03d}", LineKey=l["LineKey"],
                               ShortfallImps=int(l["GoalImpressions"] * (1 - line_pacing[l["LineKey"]][1])),
                               Remedy=r, Status=rng.choice(["Proposed", "Approved", "Delivered", "Delivered"]))
                          for n, (l, r) in enumerate(zip(mg_lines, remedies), start=1)]

    # ---------------- 18-19. Rev-share terms and settlements ----------------
    partner_accs = [a for a in accounts if a["Type"] == "Rev-Share Partner"]
    terms = [dict(PartnerKey=a["AccountKey"], PartnerName=a["Name"], SharePct=sp, Basis=bs, SettleDay=sd)
             for a, sp, bs, sd in zip(partner_accs, [30, 35, 40, 45, 50, 40],
                                      ["Net revenue", "Gross revenue", "Net revenue", "Net revenue", "Gross revenue", "Net revenue"],
                                      [15, 15, 20, 10, 25, 15])]
    T["revshare_terms.csv"] = terms
    sett = []
    disp = set(rng.sample(range(60), 3))
    for t in terms:
        for m in range(3, 13):
            rev = money(rng.uniform(40000, 220000))
            idx = len(sett)
            sett.append(dict(SettlementKey=f"RS{idx + 1:03d}", PartnerKey=t["PartnerKey"], Month=f"2026-{m:02d}",
                             Revenue=rev, Payable=money(rev * t["SharePct"] / 100),
                             Status="Disputed" if idx in disp else ("Settled" if m < 12 else "Pending")))
    T["revshare_settlements.csv"] = sett

    # ---------------- 20. Quota and territory: 48 + 6 ----------------
    reps = [("U001", "Maya Chen"), ("U002", "Leo Ortiz"), ("U003", "Priya Nair"), ("U004", "Sam Walker")] + \
        [(f"R{n:03d}", nm) for n, nm in zip(range(5, 13), ["Arjun Rao", "Meera Iyer", "Kiran Reddy", "Sana Qureshi",
                                                          "Vikram Shetty", "Divya Menon", "Rahul Varma", "Anika Das"])]
    terrs = ["Hyderabad Metro", "Andhra Coast", "Telangana North", "National Agencies", "Programmatic", "Political & Gov"]
    quotas = []
    for i4, (rk, nm) in enumerate(reps):
        for q in range(1, 5):
            quotas.append(dict(QuotaKey=f"QT-{rk}-2026Q{q}", Kind="Quota", RepKey=rk, RepName=nm, Quarter=f"2026-Q{q}",
                               Quota=rng.choice([400, 500, 600, 750, 900]) * 1000, Territory=terrs[i4 % 6]))
    for t in terrs:
        quotas.append(dict(QuotaKey=f"TR-{t.replace(' ', '_').replace('&', 'and')}", Kind="Territory", RepKey="", RepName="",
                           Quarter="", Quota="", Territory=t))
    T["quotas.csv"] = quotas

    # ================= Operational feeds =================
    placements = []
    for surf, prefix in (("CTV", "CTV"), ("App", "APP"), ("Web", "WEB")):
        for n in range(12):
            placements.append(dict(PlacementId=f"PL-{prefix}-{n + 1:02d}", Surface=surf,
                                   Format={"CTV": ["Pre-roll", "Mid-roll", "Pause"], "App": ["Banner", "Interstitial", "Rewarded video"],
                                           "Web": ["Display", "Native", "Outstream video"]}[surf][n % 3],
                                   Language="English"))
    for pidx in (0, 1, 12, 24):
        placements[pidx]["Language"] = "Telugu-first"
    for p in placements:
        if p["Language"] == "English" and rng.random() < 0.3:
            p["Language"] = "Bilingual"
    T["placements.csv"] = placements

    dayparts = ["Early morning", "Morning", "Daytime", "Evening", "Prime", "Late night"]
    dp_mult = [0.4, 0.9, 1.0, 1.3, 1.8, 0.6]
    avails = []
    for p in placements:
        base_imps = {"CTV": 60000, "App": 140000, "Web": 110000}[p["Surface"]]
        for di2, dp in enumerate(dayparts):
            for k in range(120):
                d = FWD_START + dt.timedelta(days=k)
                f_imps = int(base_imps * dp_mult[di2] * rng.uniform(0.85, 1.15) * (1.15 if d.weekday() >= 5 else 1))
                booked_pct = max(0.0, rng.uniform(0.35, 0.85) * (1 - k / 200))
                held_pct = rng.uniform(0, 0.12) * (1 - k / 160)
                avails.append(dict(PlacementId=p["PlacementId"], Daypart=dp, Date=d.isoformat(), ForecastImps=f_imps,
                                   Booked=int(f_imps * booked_pct), Held=int(f_imps * held_pct)))
    T["avail_forecast.csv"] = avails

    seg_defs = []
    interests = ["Cricket fans", "Telugu cinema", "Auto intenders", "Home buyers", "Foodies", "Travel planners",
                 "Gamers", "Students", "Small business owners", "Parents", "Fitness", "Tech early adopters"]
    bands = ["18-24", "25-34", "35-44", "45+"]
    for n in range(48):
        seg_defs.append(dict(SegmentId=f"SEG{n + 1:03d}", Definition=f"{interests[n % 12]}, age band {bands[n // 12]}",
                             ConsentBasis=rng.choice(["First-party consent", "First-party consent", "Contextual only"])))
    T["segments.csv"] = seg_defs
    sizes = []
    for s in seg_defs:
        base_size = rng.randint(40000, 600000)
        for k in range(120):
            d = HIST_START + dt.timedelta(days=k)
            sizes.append(dict(SegmentId=s["SegmentId"], Date=d.isoformat(), Size=int(base_size * (1 + k * 0.001) * rng.uniform(0.97, 1.03))))
    T["segment_sizes.csv"] = sizes

    measured = rng.sample(lines, 420)
    meas = []
    for l in measured:
        s = D.fromisoformat(l["FlightStart"])
        weekly = sum(r["Delivered"] for r in delivery if r["LineKey"] == l["LineKey"]) / 5 if False else None
        for wk in range(5):
            fp = int(l["GoalImpressions"] / 5 * rng.uniform(0.9, 1.05))
            gap = min(0.15, max(0.0, rng.gauss(0.04, 0.025))) if rng.random() > 0.06 else rng.uniform(0.10, 0.15)
            meas.append(dict(LineKey=l["LineKey"], Week=(s + dt.timedelta(days=7 * wk)).isoformat(),
                             Vendor=rng.choice(["MeasureCo", "VerifyIQ"]), FirstPartyImps=fp,
                             ThirdPartyImps=int(fp * (1 - gap)), GapPct=round(gap * 100, 1),
                             Viewability=round(rng.uniform(0.55, 0.82), 3)))
    T["measurement.csv"] = meas

    conv_camps = [c for c in campaigns if c["Goal"] in ("Conversion", "Consideration")][:60]
    conv_types = ["Lead", "Install", "Store visit", "Purchase"]
    convs = []
    for c in conv_camps:
        o = order_by[c["OrderKey"]]
        s = D.fromisoformat(o["FlightStart"])
        for k in range(35):
            d = s + dt.timedelta(days=k)
            for ct in conv_types:
                cnt = rng.randint(0, 60) if ct != "Purchase" else rng.randint(0, 25)
                convs.append(dict(CampaignKey=c["CampaignKey"], Date=d.isoformat(), ConversionType=ct, Count=cnt,
                                  AttributedRevenue=money(cnt * {"Lead": 0, "Install": 1.5, "Store visit": 6, "Purchase": 38}[ct])))
    T["conversions.csv"] = convs

    consent = []
    regimes = [("CCPA", ["Opt-out of sale", "Sensitive data", "Precise location", "Minors 13-16", "Health", "Financial"]),
               ("COPPA", ["Under 13", "Child-directed app", "Persistent identifiers", "Behavioral ads", "Contextual ads", "Parental consent"]),
               ("Sensitive categories", ["Religion", "Caste", "Health condition", "Sexual orientation", "Political affiliation", "Union membership"]),
               ("Political limits", ["Micro-targeting below district", "Issue ads disclosure", "Blackout 48h", "Foreign sponsor", "Lowest unit rate", "Record retention"])]
    for reg, catl in regimes:
        for c in catl:
            consent.append(dict(RuleId=f"CR{len(consent) + 1:03d}", Regime=reg, Category=c,
                                Allowed="Contextual only" if c in ("Contextual ads", "Lowest unit rate", "Issue ads disclosure", "Record retention", "Parental consent") else "false"))
    T["consent_rules.csv"] = consent

    bs_cats = ["Violence", "Adult", "Hate speech", "Drugs", "Alcohol", "Gambling", "Tragedy news", "Politics",
               "Religion", "Crime"]
    T["brand_safety_rules.csv"] = [dict(RuleId=f"BS{n + 1:03d}", Category=bs_cats[n % 10], Tier=n // 10 + 1 if n < 30 else 4,
                                        Action=["Block", "Review", "Allow with adjacency check"][n // 10])
                                   for n in range(30)]
    for r in T["brand_safety_rules.csv"][20:]:
        r["Tier"] = 3 if int(r["RuleId"][2:]) <= 25 else 4

    ev = [("2026-02-01", "Budget day", "Budget day"), ("2026-03-20", "Ugadi", "Festival"), ("2026-04-14", "IPL opening week", "Cricket"),
          ("2026-05-25", "IPL final", "Cricket"), ("2026-08-15", "Independence Day", "Festival"), ("2026-08-27", "Vinayaka Chavithi", "Festival"),
          ("2026-10-20", "Dussehra", "Festival"), ("2026-11-08", "Diwali", "Festival"), ("2026-11-29", "Telugu film awards", "Awards"),
          ("2027-01-14", "Sankranti", "Festival")]
    events = []
    for n in range(40):
        if n < len(ev):
            d, name, typ = ev[n]
        else:
            d = (D(2026, 1, 10) + dt.timedelta(days=(n * 13) % 440)).isoformat()
            typ = ["Election", "Cricket", "Festival", "Awards"][n % 4]
            name = f"{typ} event {n + 1}" if typ != "Election" else f"Municipal election phase {n % 5 + 1}"
        events.append(dict(EventId=f"EV{n + 1:03d}", Date=d, Name=name, Type=typ,
                           ExpectedLift=round(rng.uniform(1.05, 1.6) if typ != "Budget day" else 1.2, 2)))
    T["events.csv"] = events

    # ================= Learning loop =================
    plan_topics = [("View_Sales_Assistant", "Deal Desk/Proposal"), ("View_Sales_Assistant", "Account Growth"),
                   ("View_Sales_Assistant", "Yield & Inventory"), ("View_Ops_Agent", "Delivery & Pacing"),
                   ("View_Ops_Agent", "Ad Ops"), ("View_Ops_Agent", "Political & Compliance"),
                   ("View_Ops_Agent", "Audience & Privacy"), ("View_Ops_Agent", "Partner Revenue"),
                   ("View_Ops_Agent", "Billing & Reconciliation"), ("View_Ops_Agent", "RevOps Forecast"),
                   ("View_Ops_Agent", "Executive Brief")]
    dtypes = {"Deal Desk/Proposal": ["quote", "counter", "outcome"], "Account Growth": ["upsell", "outcome"],
              "Yield & Inventory": ["hold", "release"], "Delivery & Pacing": ["pacing", "makegood"],
              "Ad Ops": ["creative", "traffic"], "Political & Compliance": ["disclosure", "rate_check"],
              "Audience & Privacy": ["segment", "consent"], "Partner Revenue": ["settlement"],
              "Billing & Reconciliation": ["invoice", "dispute"], "RevOps Forecast": ["forecast"],
              "Executive Brief": ["brief"]}
    decisions = []
    start_ts = dt.datetime(2026, 1, 5, 9, 0)
    assignments = [(a, t) for a, t in plan_topics for _ in range(450)] + [("View_Buyer_Desk", "Buyer quote")] * 50
    rng.shuffle(assignments)
    for n, (agent, topic) in enumerate(assignments, start=1):
        dtp = rng.choice(dtypes.get(topic, ["quote"]))
        ts = start_ts + dt.timedelta(minutes=rng.randint(0, 335 * 24 * 60))
        backend = "flow" if dtp in ("pacing", "invoice", "settlement", "forecast") else "agent"
        outcome = rng.choices(["accepted", "rejected", "escalated", "no action"], weights=[55, 20, 15, 10])[0]
        decisions.append(dict(DecisionId=f"DEC{n:05d}", Agent=agent, Topic=topic, DecisionType=dtp,
                              Context=f"Example {dtp} situation for {rng.choice(advertisers)['Name']}",
                              Action=f"{dtp} recommendation v1", Outcome=outcome,
                              OutcomeValue=money(rng.uniform(0, 50000)) if outcome == "accepted" else 0,
                              PlaybookVersion="v1", Backend=backend, Shadow="false",
                              Timestamp=ts.strftime("%Y-%m-%dT%H:%M:%SZ")))
    T["decision_log.csv"] = decisions

    segs = ["Agency", "Direct", "Political", "Programmatic", "Upfront", "Telugu-first", "CTV", "Web",
            "App", "Small advertiser", "Large advertiser", "New logo"]
    rules = ["Opening discount band", "Counter step", "Walk-away floor", "Pacing alert threshold", "Makegood remedy",
             "Dispute auto-credit cap", "Hold release days", "Forecast commit haircut", "Creative resubmit nudge",
             "Disclosure check timing"]
    stats = []
    for s in segs:
        for r in rules:
            stats.append(dict(Agent="View_Sales_Assistant" if r in rules[:3] else "View_Ops_Agent", Segment=s, Rule=r,
                              Lift=round(rng.gauss(0.02, 0.04), 3), Samples=rng.randint(30, 600)))
    T["playbook_stats.csv"] = stats

    snaps = []
    for rk, nm in reps:
        quota_q = {q["Quarter"]: q["Quota"] for q in quotas if q["RepKey"] == rk}
        for wk in range(52):
            wdate = D(2026, 1, 5) + dt.timedelta(weeks=wk)
            qtr = f"2026-Q{(wdate.month - 1) // 3 + 1}"
            qq = quota_q.get(qtr, 500000)
            prog = ((wdate.month - 1) % 3 * 4.33 + wdate.day / 7) / 13
            commit = money(qq * rng.uniform(0.8, 1.05))
            snaps.append(dict(Week=wdate.isoformat(), RepKey=rk, Commit=commit, BestCase=money(commit * rng.uniform(1.05, 1.25)),
                              Actual=money(qq * min(1.2, prog * rng.uniform(0.8, 1.1)))))
    T["forecast_snapshots.csv"] = snaps
    return T


def self_check(T: dict[str, list[dict]]) -> list[str]:
    errs = []
    for name, n in EXPECTED.items():
        if len(T[name]) != n:
            errs.append(f"{name}: {len(T[name])} rows, expected {n}")
    keys = lambda name, col: {r[col] for r in T[name]}
    joins = [("brands.csv", "AccountKey", "accounts.csv", "AccountKey"),
             ("opportunities.csv", "AccountKey", "accounts.csv", "AccountKey"),
             ("quotes.csv", "OppKey", "opportunities.csv", "OppKey"),
             ("orders.csv", "OppKey", "opportunities.csv", "OppKey"),
             ("orders.csv", "AccountKey", "accounts.csv", "AccountKey"),
             ("campaigns.csv", "OrderKey", "orders.csv", "OrderKey"),
             ("line_items.csv", "OrderKey", "orders.csv", "OrderKey"),
             ("line_items.csv", "ProductCode", "products.csv", "ProductCode"),
             ("commitments.csv", "OrderKey", "orders.csv", "OrderKey"),
             ("creatives.csv", "LineKey", "line_items.csv", "LineKey"),
             ("political_records.csv", "OrderKey", "orders.csv", "OrderKey"),
             ("invoices.csv", "OrderKey", "orders.csv", "OrderKey"),
             ("payments.csv", "InvoiceKey", "invoices.csv", "InvoiceKey"),
             ("credit_memos.csv", "InvoiceKey", "invoices.csv", "InvoiceKey"),
             ("makegoods.csv", "LineKey", "line_items.csv", "LineKey"),
             ("revshare_terms.csv", "PartnerKey", "accounts.csv", "AccountKey"),
             ("revshare_settlements.csv", "PartnerKey", "revshare_terms.csv", "PartnerKey"),
             ("delivery_log.csv", "LineKey", "line_items.csv", "LineKey"),
             ("measurement.csv", "LineKey", "line_items.csv", "LineKey"),
             ("conversions.csv", "CampaignKey", "campaigns.csv", "CampaignKey"),
             ("avail_forecast.csv", "PlacementId", "placements.csv", "PlacementId"),
             ("segment_sizes.csv", "SegmentId", "segments.csv", "SegmentId")]
    for child, ccol, parent, pcol in joins:
        missing = keys(child, ccol) - keys(parent, pcol) - {""}
        if missing:
            errs.append(f"{child}.{ccol} -> {parent}: {len(missing)} keys missing, e.g. {sorted(missing)[:3]}")
    deals_with_order = {r["OrderKey"] for r in T["deals.csv"]} - {""}
    if deals_with_order - keys("orders.csv", "OrderKey"):
        errs.append("deals.csv OrderKey does not join to orders")
    # Totals equal quantity x rate, and engine rates come from the rate card.
    rc = {(r["ProductCode"], r["Tier"], r["Period"]): r for r in T["rate_card.csv"]}
    for l in T["line_items.csv"]:
        if l["LineTotal"] != line_total(l["PricingModel"], int(l["GoalQty"]), float(l["Rate"])):
            errs.append(f"{l['LineKey']}: total != qty x rate")
        if l["Source"] == "engine":
            s = D.fromisoformat(l["FlightStart"])
            r = rc[(l["ProductCode"], l["Tier"], f"{s.year}-Q{(s.month - 1) // 3 + 1}")]
            if float(r["ListRate"]) != float(l["ListRate"]) or float(l["Rate"]) + 1e-9 < float(r["FloorRate"]):
                errs.append(f"{l['LineKey']}: rate outside rate card")
    ctv = rc[("VW_CTV_PREROLL", "Standard", "2026-Q4")]
    if (float(ctv["ListRate"]), float(ctv["FloorRate"])) != (42.0, 33.6):
        errs.append("CTV Standard rate card must stay at list 42.00 / floor 33.60")
    seeds = {a["Name"] for a in T["accounts.csv"]}
    for s in ("Brightside Insurance", "Bluepeak Holdings", "Bluepeak Media", "Bluepeak Social", "Capricorn Coffee"):
        if s not in seeds:
            errs.append(f"seed missing: {s}")
    roles = {a["Name"]: a["Type"] for a in T["accounts.csv"]}
    if roles.get("Bluepeak Media") != "Agency" or roles.get("Bluepeak Social") != "Agency":
        errs.append("Bluepeak Media/Social must stay agencies")
    return errs


def write(T: dict[str, list[dict]]) -> dict:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, rows in T.items():
        with (OUT / name).open("w", newline="", encoding="utf-8") as fh:
            wr = csv.DictWriter(fh, fieldnames=list(rows[0].keys()), lineterminator="\n")
            wr.writeheader()
            wr.writerows(rows)
    counts = {name: len(rows) for name, rows in T.items()}
    summary = {g: sum(counts[n] for n in names) for g, names in GROUPS.items()}
    doc = {
        "note": "Example data. 32 tables per specs/mock-data.md; audience split into segments.csv and segment_sizes.csv, so 33 files.",
        "files": counts,
        "groups": summary,
        "total": sum(counts.values()),
    }
    (OUT / "_counts.json").write_text(json.dumps(doc, indent=1) + "\n", encoding="utf-8")
    return doc


def main() -> int:
    T = build()
    errs = self_check(T)
    doc = write(T)
    print(json.dumps(doc["groups"], indent=1), "total", doc["total"])
    if errs:
        print("SELF-CHECK FAILED:\n" + "\n".join(errs))
        return 1
    print("Engine self-check OK (33 files).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
