# Generates the View (fictional news platform) simulated dataset. All data is fictional example data.
# Seed and row logic are unchanged so the CSVs stay repeatable.
import csv, json, random, datetime as dt
from pathlib import Path
random.seed(42)
ROOT = Path(__file__).resolve().parent
CSV_DIR = ROOT / "csv"
GEN_DIR = ROOT / "generated"
CSV_DIR.mkdir(parents=True, exist_ok=True)
GEN_DIR.mkdir(parents=True, exist_ok=True)
D = dt.date
def w(name, rows):
    with open(CSV_DIR / name, "w", newline="") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0].keys())); wr.writeheader(); wr.writerows(rows)
    counts[name] = len(rows)
counts = {}

# ---------- Users / personas ----------
personas = [
 ("U001","Maya Chen","AE - Agency East","Sales","Salesforce"),("U002","Leo Ortiz","AE - Agency West","Sales","Salesforce"),
 ("U003","Priya Nair","AE - Direct Brands","Sales","Salesforce Platform"),("U004","Sam Walker","AE - Programmatic","Sales","Salesforce Platform"),
 ("U005","Ava Brooks","Sales Ops Manager","Sales Ops","Salesforce Platform"),("U006","Noah Patel","Deal Desk Analyst","Sales Ops","Salesforce Platform"),
 ("U007","Grace Kim","CSM - Agencies","Customer Success","Salesforce Platform"),("U008","Diego Silva","CSM - Brands","Customer Success","Salesforce Platform"),
 ("U009","Hannah Lee","RevOps Lead","RevOps","Salesforce Platform"),("U010","Omar Haddad","Ad Ops Scheduler","Ad Ops","Salesforce Platform"),
 ("U011","Zoe Martin","Trafficker","Ad Ops","Salesforce Platform"),("U012","Ethan Wu","Programmatic Partnerships","Programmatic","Salesforce Platform"),
 ("U013","Isla Romero","Marketing Ops","Marketing","Salesforce Platform"),("U014","Ben Carter","Billing Specialist","Finance","Salesforce Platform"),
 ("U015","Lily Evans","Rev Rec Accountant","Finance","Salesforce Platform"),("U016","Ravi Menon","Collections","Finance","Salesforce Platform"),
 ("U017","Chloe Dubois","Creative Services Lead","Services","Salesforce Platform"),("U018","Marcus Reed","Measurement Analyst","Services","Salesforce Platform"),
 ("U019","Nora Quinn","VP Sales","Exec","Salesforce"),("U020","Integration User","API only","Integration","Salesforce Integration"),
]
roles = {"Sales":"AE","Sales Ops":"Sales Ops","Customer Success":"CSM","RevOps":"RevOps","Ad Ops":"Ad Ops","Programmatic":"Programmatic",
         "Marketing":"Marketing","Finance":"Finance","Services":"Services","Exec":"VP Sales","Integration":"None"}
users = [dict(UserKey=k,Name=n,Title=t,BusinessUnit=b,RoleName=roles[b],SuggestedLicense=l,
              PermissionSetGroup=f"PSG_{b.replace(' ','_')}",Email=f"{n.split()[0].lower()}@view-example.test",TargetOrg="CPQ org (raghulearnings-dev-ed)")
         for k,n,t,b,l in personas]
w("users_personas.csv", users)
AEs=["U001","U002","U003","U004"]; CSMs=["U007","U008"]

# ---------- Accounts ----------
holdings=[("A001","Northwind Media Group"),("A002","Bluepeak Holdings")]
agencies=[("A003","Northwind Digital","A001"),("A004","Northwind Performance","A001"),("A005","Bluepeak Media","A002"),("A006","Bluepeak Social","A002"),
          ("A007","Harbor & Pine Agency",""),("A008","Summit Programmatic Partners","")]
advertisers=["Acme Motors","Fresh Basket Grocers","Lumen Telecom","Orbit Airlines","Crestline Bank","Nimbus Software","Verde Beverages",
             "Polar Outdoor Gear","Brightside Insurance","Sparrow Streaming","Atlas Home Improvement","Tidewater Cruises","Quill Education",
             "Halo Health Clinics","Kestrel Electronics","Juniper Cosmetics"]
brands=[("Acme Motors","Acme EV"),("Verde Beverages","Verde Sparkling"),("Kestrel Electronics","Kestrel Audio"),("Juniper Cosmetics","Juniper Skin")]
inds={"Acme":"Automotive","Fresh":"Retail","Lumen":"Telecom","Orbit":"Travel","Crestline":"Financial Services","Nimbus":"Technology","Verde":"CPG",
      "Polar":"Retail","Brightside":"Financial Services","Sparrow":"Media & Entertainment","Atlas":"Retail","Tidewater":"Travel","Quill":"Education",
      "Halo":"Healthcare","Kestrel":"Technology","Juniper":"CPG"}
accounts=[]
for i,n in holdings: accounts.append(dict(AccountKey=i,Name=n,Type="Holding Company",ParentKey="",Industry="Advertising",AgencyKey="",OwnerKey="U019",CSMKey="",AdServerAdvertiserId="",BillingCustomerId=f"BC-{i}",Region="North America"))
for i,n,p in agencies: accounts.append(dict(AccountKey=i,Name=n,Type="Agency",ParentKey=p,Industry="Advertising",AgencyKey="",OwnerKey=random.choice(AEs[:2]),CSMKey="U007",AdServerAdvertiserId="",BillingCustomerId=f"BC-{i}",Region=random.choice(["East","West","Central"])))
adv_keys={}
for j,n in enumerate(advertisers):
    k=f"A{9+j:03d}"; adv_keys[n]=k
    ag = random.choice(["A003","A004","A005","A006","A007","A008",""]) if j<12 else ""
    accounts.append(dict(AccountKey=k,Name=n,Type="Advertiser",ParentKey="",Industry=inds[n.split()[0]],AgencyKey=ag,OwnerKey="U003" if not ag else random.choice(AEs),
                         CSMKey="U008" if not ag else "U007",AdServerAdvertiserId=f"ADV-{5000+j}",BillingCustomerId=f"BC-{k}",Region=random.choice(["East","West","Central"])))
for j,(par,b) in enumerate(brands):
    k=f"A{25+j:03d}"; pa=[a for a in accounts if a["Name"]==par][0]
    accounts.append(dict(AccountKey=k,Name=b,Type="Brand",ParentKey=pa["AccountKey"],Industry=pa["Industry"],AgencyKey=pa["AgencyKey"],OwnerKey=pa["OwnerKey"],CSMKey=pa["CSMKey"],AdServerAdvertiserId=f"ADV-{6000+j}",BillingCustomerId=pa["BillingCustomerId"],Region=pa["Region"]))
accounts.append(dict(AccountKey="A029",Name="Pixel Exchange (SSP partner)",Type="Programmatic Partner",ParentKey="",Industry="Ad Tech",AgencyKey="",OwnerKey="U012",CSMKey="",AdServerAdvertiserId="",BillingCustomerId="BC-A029",Region="Global"))
accounts.append(dict(AccountKey="A030",Name="Bidwise DSP (DSP partner)",Type="Programmatic Partner",ParentKey="",Industry="Ad Tech",AgencyKey="",OwnerKey="U012",CSMKey="",AdServerAdvertiserId="",BillingCustomerId="BC-A030",Region="Global"))
w("accounts.csv", accounts)
rel=[dict(RelationshipKey=f"AR{n:03d}",AgencyKey=a["AgencyKey"],AdvertiserKey=a["AccountKey"],Role="Agency of Record",StartDate="2026-01-01",EndDate="2026-12-31",BillingParty=random.choice(["Agency","Advertiser"]))
     for n,a in enumerate([x for x in accounts if x["AgencyKey"] and x["Type"]=="Advertiser"],1)]
w("agency_advertiser_relationships.csv", rel)

# ---------- Contacts ----------
first=["Alex","Jordan","Taylor","Morgan","Casey","Riley","Jamie","Avery","Quinn","Drew","Parker","Reese","Skyler","Rowan","Emerson"]
last=["Hughes","Park","Bennett","Foster","Gray","Hayes","Price","Reyes","Shaw","Stone","Turner","Ward","Young","Blake","Cole"]
titles_ag=["Media Director","Media Buyer","Programmatic Lead","Account Director"]; titles_ad=["CMO","Brand Manager","Marketing Director","AP Manager"]
contacts=[]; ci=1
for a in accounts:
    if a["Type"] in ("Agency","Advertiser","Brand","Programmatic Partner"):
        for t in random.sample(titles_ag if a["Type"]!="Advertiser" else titles_ad,2):
            fn,ln=random.choice(first),random.choice(last)
            contacts.append(dict(ContactKey=f"C{ci:03d}",AccountKey=a["AccountKey"],FirstName=fn,LastName=ln,Title=t,Email=f"{fn.lower()}.{ln.lower()}{ci}@example.test",Role="Billing" if "AP" in t else "Decision Maker" if t in("CMO","Media Director","Account Director") else "Influencer")); ci+=1
w("contacts.csv", contacts)

# ---------- Products & price book ----------
P=[
 ("ADS_CTV_Impressions","CTV Impressions (CPM)","CTV","Block/List per 1k","One-time","",42.00),
 ("ADS_Display_Impressions","Display Impressions (CPM)","Display","List per 1k","One-time","",12.00),
 ("ADS_Video_Impressions","Online Video Impressions (CPM)","Video","List per 1k","One-time","",24.00),
 ("ADS_Native_Impressions","Native Article Impressions (CPM)","Native","List per 1k","One-time","",15.00),
 ("ADS_Linear_Spots","Linear :30 Spots","Linear","List per spot","One-time","",1800.00),
 ("ADS_Tentpole_Sponsorship_MDQ","Tentpole Sponsorship (MDQ by month)","Sponsorship","List, MDQ Month","Subscription (Fixed)","",25000.00),
 ("ADS_Streaming_Minutes_Overage","Streaming Minutes Overage (Usage)","Usage","Usage per 1k minutes","Usage","",3.50),
 ("ADS_Attribution_Dashboard_License","Attribution Dashboard License","Data Product","List per month","Subscription (Renewable)","",1500.00),
 ("ADS_Audience_Data_Segment","First-Party Audience Segment Fee (CPM)","Data Product","List per 1k","One-time","",3.00),
 ("ADS_Brand_Lift_Study","Brand Lift Study","Services","Block (by impressions band)","One-time","",8000.00),
 ("ADS_Creative_Production","Creative Production Package","Services","List","One-time","",5000.00),
 ("ADS_PMP_Deal_Access","Private Marketplace Deal Access (floor CPM)","Programmatic","List per 1k","One-time","",18.00),
 ("ADS_PG_Deal","Programmatic Guaranteed Deal (CPM)","Programmatic","List per 1k","One-time","",28.00),
 ("ADS_Homepage_Takeover","Homepage Takeover (per day)","Sponsorship","Block (days)","One-time","",12000.00),
 ("ADS_Newsletter_Sponsorship","Newsletter Sponsorship (per send)","Sponsorship","List per send","One-time","",2500.00),
 ("ADS_Podcast_Audio_Impressions","Podcast Audio Impressions (CPM)","Audio","List per 1k","One-time","",20.00),
 ("ADS_Measurement_Addon","Third-Party Measurement Add-on (CPM)","Data Product","List per 1k","One-time","",0.50),
 ("ADS_Brand_Safety_Addon","Brand Safety Add-on (CPM)","Data Product","List per 1k","One-time","",0.40),
 ("ADS_CTV_ALWAYS_ON_BUNDLE","CTV Always-On Bundle","Bundle","Bundle (sum of options)","Subscription (Renewable)","",0.0),
 ("ADS_Omnichannel_Campaign_Bundle","Omnichannel Campaign Bundle (10 options)","Bundle","Bundle (sum of options)","One-time","",0.0),
 ("ADS_Election_Season_Package_NEW","Election Season Package (nested: contains Omnichannel bundle)","Bundle","Bundle (nested)","One-time","NEW - nested bundle",0.0),
 ("ADS_Data_Insights_Bundle_NEW","Data and Insights Bundle (Dashboard + Audience + Measurement)","Bundle","Bundle","Subscription (Renewable)","NEW - nested child bundle",0.0),
]
CONF={"ADS_CTV_Impressions","ADS_Display_Impressions","ADS_Linear_Spots","ADS_Tentpole_Sponsorship_MDQ","ADS_Streaming_Minutes_Overage","ADS_Attribution_Dashboard_License","ADS_CTV_ALWAYS_ON_BUNDLE","ADS_Omnichannel_Campaign_Bundle"}
prods=[]; pbe=[]
for code,name,fam,pm,typ,note,price in P:
    prods.append(dict(ProductCode=code,Name=name,Family=fam,PricingNotes=pm,ChargeType=typ,Status=note if note else ("Confirmed in CPQ org (Dec 2026 read)" if code in CONF else "Assumed - map to one of the 18 ADS_ codes in the org"),
                      SBQQ__SubscriptionPricing__c="Fixed Price" if "Subscription" in typ else "",SBQQ__SubscriptionTerm__c=12 if "Subscription" in typ else "",
                      SBQQ__BillingFrequency__c="Monthly" if "Subscription" in typ or typ=="Usage" else "",
                      Unit="1,000 impressions" if "1k" in pm and fam!="Usage" else ("1,000 minutes" if fam=="Usage" else "each")))
    pbe.append(dict(PricebookName="AdSales Rate Card – Always-On 2026",ProductCode=code,UnitPrice=price,FloorPrice=round(price*0.8,2),IsActive="true",CurrencyIsoCode="USD"))
w("products.csv", prods); w("pricebook_entries.csv", pbe)
opts=[]
omni=["ADS_CTV_Impressions","ADS_Display_Impressions","ADS_Video_Impressions","ADS_Native_Impressions","ADS_Podcast_Audio_Impressions","ADS_Newsletter_Sponsorship","ADS_Homepage_Takeover","ADS_Audience_Data_Segment","ADS_Measurement_Addon","ADS_Brand_Safety_Addon"]
for n,c in enumerate(omni,1): opts.append(dict(ParentBundle="ADS_Omnichannel_Campaign_Bundle",Feature="Media" if n<=7 else "Data and Safety",OptionProduct=c,Number=n*10,Required="true" if c=="ADS_Brand_Safety_Addon" else "false",Selected="true" if n<=2 else "false",OptionType="Component"))
for n,c in enumerate(["ADS_CTV_Impressions","ADS_Attribution_Dashboard_License","ADS_Streaming_Minutes_Overage"],1): opts.append(dict(ParentBundle="ADS_CTV_ALWAYS_ON_BUNDLE",Feature="Always-On",OptionProduct=c,Number=n*10,Required="true",Selected="true",OptionType="Component"))
for n,c in enumerate(["ADS_Attribution_Dashboard_License","ADS_Audience_Data_Segment","ADS_Measurement_Addon"],1): opts.append(dict(ParentBundle="ADS_Data_Insights_Bundle_NEW",Feature="Insights",OptionProduct=c,Number=n*10,Required="false",Selected="true",OptionType="Component"))
for n,c in enumerate(["ADS_Omnichannel_Campaign_Bundle","ADS_Data_Insights_Bundle_NEW","ADS_Tentpole_Sponsorship_MDQ","ADS_Brand_Lift_Study"],1): opts.append(dict(ParentBundle="ADS_Election_Season_Package_NEW",Feature="Package",OptionProduct=c,Number=n*10,Required="true" if n<=2 else "false",Selected="true",OptionType="Component"))
w("product_options.csv", opts)

# ---------- Leads / campaigns ----------
camps=[dict(CampaignKey="MC01",Name="2026 Upfront Webinar",Type="Webinar",StartDate="2026-02-10",Status="Completed"),
       dict(CampaignKey="MC02",Name="Election Season Media Kit",Type="Content",StartDate="2026-05-01",Status="Completed"),
       dict(CampaignKey="MC03",Name="CTV Advertiser Summit",Type="Event",StartDate="2026-09-15",Status="Completed"),
       dict(CampaignKey="MC04",Name="Holiday Retail Outreach",Type="Email",StartDate="2026-10-01",Status="In Progress")]
w("marketing_campaigns.csv", camps)
leads=[]; cms=[]
cos=["Granite Furniture","Bayview Realty","Cobalt Fitness","Meadow Pet Foods","Ironclad Tools","Sunrise Bakery","Vista Optical","Echo Gaming","Harvest Farms","Pinnacle Watches",
     "Silverline Rail","Coral Resorts","Maple Credit Union","Nova Robotics","Zephyr Bikes","Aurora Jewelry","Delta Logistics","Fable Books","Glacier Water","Ivy Fashion"]
for n,co in enumerate(cos*2,1):
    fn,ln=random.choice(first),random.choice(last)
    st=random.choice(["Open","Working","MQL","SQL","Converted","Disqualified"])
    leads.append(dict(LeadKey=f"L{n:03d}",Company=co+("" if n<=20 else " Group"),FirstName=fn,LastName=ln,Title=random.choice(titles_ad),Email=f"{fn.lower()}.{ln.lower()}{n}@example.test",
                      LeadSource=random.choice(["Webinar","Content","Event","Paid Social","Inbound Web"]),Status=st,Score=random.randint(10,99),OwnerKey="U013" if st in("Open","MQL") else random.choice(AEs),
                      ConvertedAccountKey=random.choice(list(adv_keys.values())) if st=="Converted" else ""))
    cms.append(dict(CampaignKey=random.choice(camps)["CampaignKey"],MemberKey=f"L{n:03d}",MemberType="Lead",Status=random.choice(["Sent","Responded","Attended"])))
for c in random.sample(contacts,25): cms.append(dict(CampaignKey=random.choice(camps)["CampaignKey"],MemberKey=c["ContactKey"],MemberType="Contact",Status=random.choice(["Sent","Responded","Attended"])))
w("leads.csv", leads); w("campaign_members.csv", cms)

# ---------- Opportunities, quotes, lines ----------
price={p[0]:p[6] for p in P}
buyers=[a for a in accounts if a["Type"] in("Advertiser","Brand")]
stages=["Prospecting","Discovery","Proposal","Negotiation","Closed Won","Closed Won","Closed Won","Closed Lost"]
opps=[]; quotes=[]; qls=[]; orders=[]; flights=[]
ql=1
for n in range(1,61):
    a=random.choice(buyers); st=random.choice(stages); start=D(2026,random.randint(1,10),1)
    otype=random.choice(["New Business","New Business","Renewal","Upsell/Amendment"])
    ok=f"O{n:03d}"; qk=f"Q{n:03d}"
    lines=[]
    mix=random.choice([["ADS_CTV_Impressions","ADS_Display_Impressions"],["ADS_Omnichannel_Campaign_Bundle"],["ADS_Tentpole_Sponsorship_MDQ","ADS_Video_Impressions"],
                       ["ADS_CTV_ALWAYS_ON_BUNDLE"],["ADS_PG_Deal"],["ADS_Election_Season_Package_NEW"],["ADS_Native_Impressions","ADS_Brand_Lift_Study"]])
    total=0
    for code in mix:
        if code=="ADS_Tentpole_Sponsorship_MDQ":
            for seg in range(3):
                m=D(start.year,min(start.month+seg,12),1)
                amt=price[code]*(0.9 if seg==2 else 1); total+=amt
                qls.append(dict(QuoteLineKey=f"QL{ql:04d}",QuoteKey=qk,ProductCode=code,ParentLineKey="",SegmentLabel=f"Month {seg+1}",SegmentIndex=seg+1,StartDate=m.isoformat(),
                                Quantity=1,ListUnitPrice=price[code],AdditionalDiscountPct=10 if seg==2 else 0,NetTotal=round(amt,2),Unit="each")); ql+=1
        elif "BUNDLE" in code.upper() or "Package" in code:
            parent=f"QL{ql:04d}"
            qls.append(dict(QuoteLineKey=parent,QuoteKey=qk,ProductCode=code,ParentLineKey="",SegmentLabel="",SegmentIndex="",StartDate=start.isoformat(),Quantity=1,ListUnitPrice=0,AdditionalDiscountPct=0,NetTotal=0,Unit="bundle")); ql+=1
            kids=[o["OptionProduct"] for o in opts if o["ParentBundle"]==code and o["Selected"]=="true"]
            for kc in kids:
                if "BUNDLE" in kc.upper() or "_NEW" in kc:
                    sub=f"QL{ql:04d}"; qls.append(dict(QuoteLineKey=sub,QuoteKey=qk,ProductCode=kc,ParentLineKey=parent,SegmentLabel="",SegmentIndex="",StartDate=start.isoformat(),Quantity=1,ListUnitPrice=0,AdditionalDiscountPct=0,NetTotal=0,Unit="bundle")); ql+=1
                    for gk in [o["OptionProduct"] for o in opts if o["ParentBundle"]==kc and o["Selected"]=="true"][:3]:
                        q=random.choice([500,1000,2000]) if "Impressions" in gk or "Segment" in gk or "Addon" in gk else 1
                        amt=q*price[gk]; total+=amt
                        qls.append(dict(QuoteLineKey=f"QL{ql:04d}",QuoteKey=qk,ProductCode=gk,ParentLineKey=sub,SegmentLabel="",SegmentIndex="",StartDate=start.isoformat(),Quantity=q,ListUnitPrice=price[gk],AdditionalDiscountPct=0,NetTotal=round(amt,2),Unit="1k" if q>1 else "each")); ql+=1
                else:
                    q=random.choice([1000,2500,5000]) if "Impressions" in kc or "Segment" in kc or "Addon" in kc else (12 if "License" in kc else 1)
                    amt=q*price[kc]; total+=amt
                    qls.append(dict(QuoteLineKey=f"QL{ql:04d}",QuoteKey=qk,ProductCode=kc,ParentLineKey=parent,SegmentLabel="",SegmentIndex="",StartDate=start.isoformat(),Quantity=q,ListUnitPrice=price[kc],AdditionalDiscountPct=0,NetTotal=round(amt,2),Unit="1k" if q>12 else "each")); ql+=1
        else:
            q=random.choice([1000,2500,5000,10000]) if "Impressions" in code or "Deal" in code else 1
            disc=random.choice([0,5,10,15,22])
            amt=q*price[code]*(1-disc/100); total+=amt
            qls.append(dict(QuoteLineKey=f"QL{ql:04d}",QuoteKey=qk,ProductCode=code,ParentLineKey="",SegmentLabel="",SegmentIndex="",StartDate=start.isoformat(),Quantity=q,ListUnitPrice=price[code],AdditionalDiscountPct=disc,NetTotal=round(amt,2),Unit="1k" if q>1 else "each")); ql+=1
    end=start+dt.timedelta(days=random.choice([60,90,120]))
    agency=a["AgencyKey"]
    opps.append(dict(OpportunityKey=ok,Name=f"{a['Name']} - {start.strftime('%b')} 2026 {otype}",AccountKey=a["AccountKey"],AgencyKey=agency,OwnerKey=a["OwnerKey"],
                     StageName=st,Type=otype,CloseDate=(start-dt.timedelta(days=14)).isoformat(),Amount=round(total,2),FlightStart=start.isoformat(),FlightEnd=end.isoformat(),
                     LeadSourceKey=random.choice(leads)["LeadKey"] if otype=="New Business" else ""))
    maxdisc=max([l["AdditionalDiscountPct"] for l in qls if l["QuoteKey"]==qk]+[0])
    qstatus="Accepted" if st=="Closed Won" else ("Rejected" if st=="Closed Lost" else random.choice(["Draft","In Review","Approved"]))
    quotes.append(dict(QuoteKey=qk,OpportunityKey=ok,AccountKey=a["AccountKey"],Primary="true",Status=qstatus,StartDate=start.isoformat(),EndDate=end.isoformat(),
                       NetAmount=round(total,2),MaxLineDiscountPct=maxdisc,ApprovalRequired="true" if maxdisc>=15 else "false",ApprovalLevel="Sales Director" if 15<=maxdisc<20 else ("Finance + VP" if maxdisc>=20 else ""),
                       QuoteType="Amendment" if otype=="Upsell/Amendment" else ("Renewal" if otype=="Renewal" else "Quote")))
    if st=="Closed Won":
        io=f"IO{n:03d}"
        orders.append(dict(OrderKey=io,QuoteKey=qk,OpportunityKey=ok,AccountKey=a["AccountKey"],BillToAccountKey=agency or a["AccountKey"],Status="Activated",EffectiveDate=start.isoformat(),EndDate=end.isoformat(),
                           TotalAmount=round(total,2),AdServerOrderId=f"ADSRV-{70000+n}",ERPSalesOrderId=f"ERP-SO-{9000+n}",ContractKey=f"CT{n:03d}"))
        for l in [x for x in qls if x["QuoteKey"]==qk and int(x["Quantity"])>12 and ("Impressions" in x["ProductCode"] or "Deal" in x["ProductCode"])]:
            flights.append(dict(FlightKey=f"FL{len(flights)+1:04d}",OrderKey=io,QuoteLineKey=l["QuoteLineKey"],ProductCode=l["ProductCode"],Start=start,End=end,GoalImpr=int(l["Quantity"])*1000,CPM=l["ListUnitPrice"]*(1-l["AdditionalDiscountPct"]/100)))
w("opportunities.csv", opps); w("quotes.csv", quotes); w("quote_lines.csv", qls); w("orders_ios.csv", orders)
w("flights.csv",[dict(FlightKey=f["FlightKey"],OrderKey=f["OrderKey"],QuoteLineKey=f["QuoteLineKey"],ProductCode=f["ProductCode"],StartDate=f["Start"].isoformat(),EndDate=f["End"].isoformat(),GoalImpressions=f["GoalImpr"],NetCPM=round(f["CPM"],2),AdServerLineItemId=f"LI-{80000+i}") for i,f in enumerate(flights)])

# ---------- Delivery daily ----------
deliv=[]; today=D(2026,12,6)
for f in flights:
    days=(f["End"]-f["Start"]).days+1; daily=f["GoalImpr"]/days; pace=random.choice([0.78,0.9,1.0,1.05,1.12])
    d=f["Start"]
    while d<=min(f["End"],today):
        imp=int(daily*pace*random.uniform(0.85,1.15))
        deliv.append(dict(delivery_id=f"{f['FlightKey']}-{d.isoformat()}",flight_id=f["FlightKey"],ad_server_line_item_id=f"LI-{80000+flights.index(f)}",order_id=f["OrderKey"],product_code=f["ProductCode"],
                          delivery_date=d.isoformat()+"T00:00:00Z",impressions=imp,clicks=int(imp*random.uniform(0.001,0.004)),completed_views=int(imp*random.uniform(0.6,0.9)) if "CTV" in f["ProductCode"] or "Video" in f["ProductCode"] else 0,
                          viewable_impressions=int(imp*random.uniform(0.55,0.8)),spend=round(imp/1000*f["CPM"],2)))
        d+=dt.timedelta(days=1)
w("delivery_daily.csv", deliv)

# ---------- Programmatic deals and bid logs ----------
deals=[]; bids=[]
for n in range(1,13):
    a=random.choice(buyers); typ=random.choice(["PMP","PMP","Programmatic Guaranteed"])
    deals.append(dict(DealKey=f"DL{n:03d}",DealId=f"VIEW-{typ[:2].upper()}-{1000+n}",DealType=typ,SSPPartnerKey="A029",DSPPartnerKey="A030",BuyerAccountKey=a["AccountKey"],
                      FloorCPM=random.choice([14,16,18,22]) if typ=="PMP" else "",FixedCPM=random.choice([26,28,30]) if typ!="PMP" else "",
                      GoalImpressions=random.choice([500000,1000000]) if typ!="PMP" else "",StartDate="2026-10-01",EndDate="2026-12-31",Status="Active"))
for n in range(1,1501):
    dl=random.choice(deals); floor=float(dl["FloorCPM"] or dl["FixedCPM"]); bid=round(floor*random.uniform(0.7,1.5),2); won=bid>=floor and random.random()<0.6
    bids.append(dict(bid_id=f"BID{n:05d}",deal_id=dl["DealId"],timestamp=(dt.datetime(2026,11,1)+dt.timedelta(minutes=random.randint(0,50000))).isoformat()+"Z",
                     dsp="Bidwise DSP",ssp="Pixel Exchange",bid_cpm=bid,floor_cpm=floor,won=str(won).lower(),clearing_cpm=round(max(floor,bid*0.95),2) if won else "",
                     placement=random.choice(["homepage_top","article_inline","video_preroll","ctv_midroll"])))
w("programmatic_deals.csv", deals); w("bid_logs.csv", bids)

# ---------- Invoices, payments ----------
inv=[]; pay=[]; k=1
for o in orders:
    s=D.fromisoformat(o["EffectiveDate"]); e=D.fromisoformat(o["EndDate"]); m=D(s.year,s.month,1)
    spend_by_month={}
    for r in deliv:
        if r["order_id"]==o["OrderKey"]:
            dd=D.fromisoformat(r["delivery_date"][:10]); spend_by_month.setdefault((dd.year,dd.month),0); spend_by_month[(dd.year,dd.month)]+=r["spend"]
    if not spend_by_month: spend_by_month={(s.year,s.month):o["TotalAmount"]}
    for (y,mo),amt in sorted(spend_by_month.items()):
        idate=D(y,mo,28); due=idate+dt.timedelta(days=60)
        status="Paid" if due<today and random.random()<0.75 else ("Overdue" if due<today else "Open")
        ik=f"INV{k:04d}"; k+=1
        inv.append(dict(InvoiceKey=ik,OrderKey=o["OrderKey"],BillToAccountKey=o["BillToAccountKey"],ERPInvoiceId=f"ERP-INV-{20000+k}",InvoiceDate=idate.isoformat(),DueDate=due.isoformat(),
                        Amount=round(amt,2),BillingBasis="Delivered (broadcast month)",Status=status,RevRecMethod="Ratably by delivery"))
        if status=="Paid": pay.append(dict(PaymentKey=f"PAY{len(pay)+1:04d}",InvoiceKey=ik,PaymentDate=(idate+dt.timedelta(days=random.randint(30,58))).isoformat(),Amount=round(amt,2),Method=random.choice(["ACH","Wire"])))
w("invoices.csv", inv); w("payments.csv", pay)

# ---------- Cases ----------
subj=["Under-delivery on CTV line","Creative rejected by ad server","Makegood request","Invoice discrepancy","Dashboard login issue","Brand safety concern","Pacing report request","Audience segment mismatch"]
cases=[]
for n in range(1,31):
    o=random.choice(orders); s=random.choice(subj)
    cases.append(dict(CaseKey=f"CS{n:03d}",AccountKey=o["AccountKey"],OrderKey=o["OrderKey"],Subject=s,Type="Billing" if "Invoice" in s else ("Ad Ops" if s in subj[:3] else "Success"),
                      Priority=random.choice(["Low","Medium","High"]),Status=random.choice(["New","Working","Escalated","Closed"]),OwnerKey=random.choice(CSMs),CreatedDate=f"2026-{random.randint(3,12):02d}-{random.randint(1,5):02d}"))
w("cases.csv", cases)

# ---------- Postman collection ----------
def req(name, method, path, body=None, resp=None, code=200):
    r={"name":name,"request":{"method":method,"header":[{"key":"Content-Type","value":"application/json"},{"key":"Idempotency-Key","value":"{{$guid}}"}],
       "url":{"raw":"{{baseUrl}}"+path,"host":["{{baseUrl}}"],"path":[p for p in path.strip('/').split('/')]}},
       "response":[{"name":name+" - example","originalRequest":{"method":method,"url":{"raw":"{{baseUrl}}"+path}},"code":code,"header":[{"key":"Content-Type","value":"application/json"}],"body":json.dumps(resp or {},indent=2)}]}
    if body: r["request"]["body"]={"mode":"raw","raw":json.dumps(body,indent=2)}
    return r
o0=orders[0]; f0=[f for f in flights if f["OrderKey"]==o0["OrderKey"]][0]
col={"info":{"name":"View Simulated External Systems (fictional)","schema":"https://schema.getpostman.com/json/collection/v2.1.0/collection.json",
             "description":"Mock contracts for the fictional View ad business. Create a Postman mock server from this collection; examples become mock responses."},
     "variable":[{"key":"baseUrl","value":"https://YOUR-MOCK-ID.mock.pstmn.io"}],
     "item":[
      {"name":"Ad Server","item":[
        req("Create order","POST","/adserver/v1/orders",{"externalOrderId":o0["OrderKey"],"advertiserId":"ADV-5001","name":"Example order","startDate":o0["EffectiveDate"],"endDate":o0["EndDate"]},{"adServerOrderId":o0["AdServerOrderId"],"status":"DRAFT"},201),
        req("Create line item","POST","/adserver/v1/orders/{{adServerOrderId}}/lineitems",{"externalLineId":f0["FlightKey"],"productCode":f0["ProductCode"],"goalImpressions":f0["GoalImpr"],"netCpm":round(f0["CPM"],2)},{"lineItemId":"LI-80000","status":"READY"},201),
        req("Availability forecast","POST","/adserver/v1/forecast",{"productCode":"ADS_CTV_Impressions","startDate":"2027-01-01","endDate":"2027-01-31","impressions":2000000},{"available":1650000,"contended":350000,"confidence":0.82}),
        req("Daily delivery report","GET","/adserver/v1/reports/delivery?date=2026-12-05",None,{"rows":deliv[:3]})]},
      {"name":"SSP","item":[
        req("Create deal","POST","/ssp/v1/deals",{"dealId":deals[0]["DealId"],"type":deals[0]["DealType"],"floorCpm":deals[0]["FloorCPM"] or deals[0]["FixedCPM"]},{"dealId":deals[0]["DealId"],"status":"ACTIVE"},201),
        req("Deal performance","GET","/ssp/v1/deals/{{dealId}}/stats",None,{"dealId":deals[0]["DealId"],"bids":1200,"wins":610,"avgClearingCpm":19.4})]},
      {"name":"DSP","item":[
        req("Accept deal","POST","/dsp/v1/deals/{{dealId}}/accept",{"buyerSeat":"seat-123"},{"accepted":True}),
        req("Bid log extract","GET","/dsp/v1/bidlogs?dealId={{dealId}}",None,{"rows":bids[:3]})]},
      {"name":"Measurement","item":[
        req("Audience measurement","GET","/measurement/v1/campaigns/{{adServerOrderId}}/reach",None,{"reach":420000,"frequency":3.1,"onTargetPct":0.71,"note":"example data"})]},
      {"name":"ERP / Billing","item":[
        req("Create sales order","POST","/erp/v1/salesorders",{"orderId":o0["OrderKey"],"billTo":o0["BillToAccountKey"],"amount":o0["TotalAmount"]},{"erpSalesOrderId":o0["ERPSalesOrderId"]},201),
        req("Invoice status","GET","/erp/v1/invoices/{{erpInvoiceId}}",None,{k_:v for k_,v in inv[0].items()}),
        req("Payment webhook (outbound to Salesforce)","POST","/erp/v1/webhooks/test-payment",pay[0] if pay else {},{"delivered":True})]},
      {"name":"Marketing automation","item":[
        req("Lead score update","POST","/mkt/v1/leads/score",{"email":leads[0]["Email"],"score":82},{"ok":True})]},
      {"name":"Clean room","item":[
        req("Audience overlap","POST","/cleanroom/v1/overlap",{"advertiserSegmentId":"seg-abc","publisherSegmentId":"view-sports-fans"},{"overlapPct":0.18,"matchedHouseholdsBand":"100k-250k"})]}]}
json.dump(col, open(GEN_DIR / "postman_collection.json", "w"), indent=2)
counts["postman/view_external_systems.postman_collection.json"] = "generated separately; see external/postman/"
json.dump(counts, open(CSV_DIR / "_counts.json", "w"), indent=1)
print(json.dumps(counts, indent=1))

# ---------- Engine tables (P0, specs/mock-data.md) ----------
# Separate Random(42) inside data/engine.py, so the CSVs above stay byte-identical.
import sys
sys.path.insert(0, str(ROOT))
import engine
if engine.main() != 0:
    raise SystemExit("engine self-check failed")
