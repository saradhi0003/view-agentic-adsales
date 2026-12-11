#!/usr/bin/env python3
"""Write the repetitive Salesforce XML for View.

The files under force-app/ are what `sf project deploy` reads. Re-run this
script after editing the field lists below, then review the diff.
"""
from __future__ import annotations

import html
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAIN = ROOT / "force-app" / "main" / "default"
CPQ = ROOT / "force-app" / "cpq" / "default"
NS = "http://soap.sforce.com/2006/04/metadata"


def x(text: str) -> str:
    return html.escape(str(text), quote=False)


def write(path: Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(body.strip() + "\n", encoding="utf-8")


def text(name, label, length=80, external=False, unique=False, required=False):
    return {
        "kind": "text",
        "name": name,
        "label": label,
        "length": length,
        "external": external,
        "unique": unique,
        "required": required,
    }


def lookup(name, label, ref, rel, rel_label):
    return {
        "kind": "lookup",
        "name": name,
        "label": label,
        "ref": ref,
        "rel": rel,
        "rel_label": rel_label,
    }


def picklist(name, label, values, default=None):
    return {"kind": "picklist", "name": name, "label": label, "values": values, "default": default}


def currency(name, label, precision=16, scale=2):
    return {"kind": "currency", "name": name, "label": label, "precision": precision, "scale": scale}


def number(name, label, precision=18, scale=0):
    return {"kind": "number", "name": name, "label": label, "precision": precision, "scale": scale}


def date(name, label):
    return {"kind": "date", "name": name, "label": label}


def datetime_field(name, label):
    return {"kind": "datetime", "name": name, "label": label}


def longtext(name, label, length=32768):
    return {"kind": "longtext", "name": name, "label": label, "length": length}


def checkbox(name, label):
    return {"kind": "checkbox", "name": name, "label": label}


def key(length=40):
    return text("View_Key__c", "View Key", length, external=True, unique=True, required=True)


CUSTOM = {
    "Insertion_Order__c": {
        "label": "Insertion Order",
        "plural": "Insertion Orders",
        "autonumber": ("IO-{0000}", "Insertion Order Number"),
        "description": "Fictional View insertion order. Kept off the standard Order so a CPQ org can still own Order.",
        "fields": [
            key(),
            lookup("Account__c", "Account", "Account", "Insertion_Orders", "Insertion Orders"),
            lookup("Bill_To_Account__c", "Bill To Account", "Account", "Bill_To_Insertion_Orders", "Bill-To Insertion Orders"),
            lookup("Opportunity__c", "Opportunity", "Opportunity", "Insertion_Orders", "Insertion Orders"),
            lookup("Quote__c", "Quote", "Quote", "Insertion_Orders", "Insertion Orders"),
            picklist("Status__c", "Status", ["Draft", "Activated", "Completed", "Cancelled"], "Draft"),
            date("Effective_Date__c", "Effective Date"),
            date("End_Date__c", "End Date"),
            currency("Total_Amount__c", "Total Amount"),
            text("Ad_Server_Order_Id__c", "Ad Server Order Id", 40, external=True, unique=True),
            text("ERP_Sales_Order_Id__c", "ERP Sales Order Id", 40, external=True, unique=True),
            text("Contract_Key__c", "Contract Key", 20),
        ],
    },
    "Flight__c": {
        "label": "Flight",
        "plural": "Flights",
        "autonumber": ("FL-{0000}", "Flight Number"),
        "description": "One delivery goal for an impression product on an insertion order.",
        "fields": [
            key(),
            lookup("Insertion_Order__c", "Insertion Order", "Insertion_Order__c", "Flights", "Flights"),
            lookup("Opportunity__c", "Opportunity", "Opportunity", "Flights", "Flights"),
            lookup("Account__c", "Account", "Account", "Flights", "Flights"),
            text("Product_Code__c", "Product Code", 80),
            date("Start_Date__c", "Start Date"),
            date("End_Date__c", "End Date"),
            number("Goal_Impressions__c", "Goal Impressions"),
            currency("Net_CPM__c", "Net CPM"),
            text("Ad_Server_Line_Item_Id__c", "Ad Server Line Item Id", 40, external=True, unique=True),
            text("Quote_Line_Key__c", "Quote Line Key", 20),
        ],
    },
    "Delivery_Daily__c": {
        "label": "Delivery Daily",
        "plural": "Delivery Daily",
        "autonumber": ("DLV-{000000}", "Delivery Number"),
        "description": "CRM mirror of one day of ad delivery. The full stream is meant for Data 360; this object is the Phase 1 slice the agent can query.",
        "fields": [
            key(80),
            lookup("Flight__c", "Flight", "Flight__c", "Daily_Deliveries", "Daily Deliveries"),
            lookup("Insertion_Order__c", "Insertion Order", "Insertion_Order__c", "Daily_Deliveries", "Daily Deliveries"),
            text("Product_Code__c", "Product Code", 80),
            text("Ad_Server_Line_Item_Id__c", "Ad Server Line Item Id", 40),
            datetime_field("Delivery_Date__c", "Delivery Date"),
            number("Impressions__c", "Impressions"),
            number("Clicks__c", "Clicks"),
            number("Completed_Views__c", "Completed Views"),
            number("Viewable_Impressions__c", "Viewable Impressions"),
            currency("Spend__c", "Spend"),
        ],
    },
    "Programmatic_Deal__c": {
        "label": "Programmatic Deal",
        "plural": "Programmatic Deals",
        "autonumber": ("DL-{0000}", "Deal Number"),
        "description": "Private marketplace or programmatic guaranteed deal. Fictional example data.",
        "fields": [
            key(),
            text("Deal_Id__c", "Deal Id", 40, external=True, unique=True, required=True),
            picklist("Deal_Type__c", "Deal Type", ["PMP", "Programmatic Guaranteed"]),
            lookup("Buyer_Account__c", "Buyer Account", "Account", "Buyer_Programmatic_Deals", "Buyer Programmatic Deals"),
            lookup("SSP_Partner__c", "SSP Partner", "Account", "SSP_Programmatic_Deals", "SSP Programmatic Deals"),
            lookup("DSP_Partner__c", "DSP Partner", "Account", "DSP_Programmatic_Deals", "DSP Programmatic Deals"),
            lookup("Opportunity__c", "Opportunity", "Opportunity", "Programmatic_Deals", "Programmatic Deals"),
            currency("Floor_CPM__c", "Floor CPM"),
            currency("Fixed_CPM__c", "Fixed CPM"),
            number("Goal_Impressions__c", "Goal Impressions"),
            date("Start_Date__c", "Start Date"),
            date("End_Date__c", "End Date"),
            picklist("Status__c", "Status", ["Draft", "Active", "Paused", "Ended"], "Draft"),
        ],
    },
    "Agent_Run_Log__c": {
        "label": "Agent Run Log",
        "plural": "Agent Run Logs",
        "autonumber": ("RUN-{000000}", "Run Number"),
        "description": "One recorded agent or tool call: input, tool calls, outcome, guardrail hits, latency, and model.",
        "fields": [
            key(80),
            text("Agent__c", "Agent", 80),
            text("Topic__c", "Topic", 80),
            longtext("Input__c", "Input"),
            longtext("Tool_Calls__c", "Tool Calls"),
            longtext("Outcome__c", "Outcome"),
            longtext("Guardrail_Hits__c", "Guardrail Hits"),
            number("Latency_Ms__c", "Latency Ms"),
            text("Model__c", "Model", 80),
            datetime_field("Run_Timestamp__c", "Run Timestamp"),
            text("Backend__c", "Backend", 40),
            lookup("Opportunity__c", "Opportunity", "Opportunity", "Agent_Run_Logs", "Agent Run Logs"),
        ],
    },
    "Agency_Relationship__c": {
        "label": "Agency Relationship",
        "plural": "Agency Relationships",
        "autonumber": ("AR-{0000}", "Relationship Number"),
        "description": "Which agency buys for which advertiser, and who is billed.",
        "fields": [
            key(),
            lookup("Agency__c", "Agency", "Account", "Agency_Relationships", "Agency Relationships"),
            lookup("Advertiser__c", "Advertiser", "Account", "Advertiser_Relationships", "Advertiser Relationships"),
            text("Role__c", "Role", 80),
            date("Start_Date__c", "Start Date"),
            date("End_Date__c", "End Date"),
            picklist("Billing_Party__c", "Billing Party", ["Agency", "Advertiser"]),
        ],
    },
    "Invoice__c": {
        "label": "Invoice",
        "plural": "Invoices",
        "autonumber": ("INV-{0000}", "Invoice Number"),
        "description": "CRM mirror of an ERP invoice for the fictional View business. The ERP mock remains the billing system.",
        "fields": [
            key(),
            lookup("Insertion_Order__c", "Insertion Order", "Insertion_Order__c", "Invoices", "Invoices"),
            lookup("Bill_To_Account__c", "Bill To Account", "Account", "Invoices", "Invoices"),
            text("ERP_Invoice_Id__c", "ERP Invoice Id", 40, external=True, unique=True),
            date("Invoice_Date__c", "Invoice Date"),
            date("Due_Date__c", "Due Date"),
            currency("Amount__c", "Amount"),
            text("Billing_Basis__c", "Billing Basis", 80),
            picklist("Status__c", "Status", ["Open", "Paid", "Overdue"], "Open"),
            text("Rev_Rec_Method__c", "Rev Rec Method", 80),
        ],
    },
    "Payment__c": {
        "label": "Payment",
        "plural": "Payments",
        "autonumber": ("PAY-{0000}", "Payment Number"),
        "description": "CRM mirror of a payment the ERP mock applied to an invoice.",
        "fields": [
            key(),
            lookup("Invoice__c", "Invoice", "Invoice__c", "Payments", "Payments"),
            date("Payment_Date__c", "Payment Date"),
            currency("Amount__c", "Amount"),
            picklist("Method__c", "Method", ["ACH", "Wire"]),
        ],
    },
}

STANDARD = {
    "Account": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        text("View_Account_Type__c", "View Account Type", 40),
        text("View_Industry__c", "View Industry", 80),
        text("View_Region__c", "View Region", 40),
        text("Ad_Server_Advertiser_Id__c", "Ad Server Advertiser Id", 40, external=True, unique=True),
        text("Billing_Customer_Id__c", "Billing Customer Id", 40),
        lookup("Agency__c", "Agency", "Account", "Client_Accounts", "Client Accounts"),
        text("Owner_Key__c", "Owner Key", 10),
        text("CSM_Key__c", "CSM Key", 10),
    ],
    "Contact": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        text("View_Role__c", "View Role", 40),
    ],
    "Lead": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        text("View_Status__c", "View Status", 40),
        text("View_Lead_Source__c", "View Lead Source", 40),
        number("View_Score__c", "View Score", 3, 0),
        text("View_Owner_Key__c", "View Owner Key", 10),
        text("Converted_Account_Key__c", "Converted Account Key", 10),
    ],
    "Campaign": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
    ],
    "CampaignMember": [
        text("View_Key__c", "View Key", 40, external=True, unique=True),
        text("View_Response__c", "View Response", 40),
    ],
    "Opportunity": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        lookup("Agency__c", "Agency", "Account", "Agency_Opportunities", "Agency Opportunities"),
        date("Flight_Start__c", "Flight Start"),
        date("Flight_End__c", "Flight End"),
        text("View_Type__c", "View Type", 40),
        text("View_Source_Stage__c", "View Source Stage", 40),
        text("View_Lead_Key__c", "View Lead Key", 10),
        text("View_Owner_Key__c", "View Owner Key", 10),
    ],
    "Product2": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
        text("View_Family__c", "View Family", 40),
        text("View_Charge_Type__c", "View Charge Type", 80),
        text("View_Pricing_Notes__c", "View Pricing Notes", 80),
        text("View_Status__c", "View Status", 255),
        text("View_Unit__c", "View Unit", 40),
    ],
    "Pricebook2": [
        text("View_Key__c", "View Key", 40, external=True, unique=True),
    ],
    "PricebookEntry": [
        text("View_Key__c", "View Key", 120, external=True, unique=True),
        currency("Floor_Price__c", "Floor Price"),
    ],
    "Quote": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        number("View_Max_Discount_Pct__c", "View Max Discount Pct", 5, 2),
        checkbox("View_Approval_Required__c", "View Approval Required"),
        text("View_Approval_Level__c", "View Approval Level", 40),
        text("View_Quote_Type__c", "View Quote Type", 40),
        currency("View_Net_Amount__c", "View Net Amount"),
        text("View_Source_Status__c", "View Source Status", 40),
    ],
    "Case": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        lookup("Insertion_Order__c", "Insertion Order", "Insertion_Order__c", "Cases", "Cases"),
        text("View_Type__c", "View Type", 40),
        text("View_Owner_Key__c", "View Owner Key", 10),
        text("Order_Key__c", "Order Key", 20),
    ],
}

CPQ_FIELDS = {
    "SBQQ__Quote__c": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        number("View_Max_Discount_Pct__c", "View Max Discount Pct", 5, 2),
        checkbox("View_Approval_Required__c", "View Approval Required"),
        text("View_Approval_Level__c", "View Approval Level", 40),
        text("View_Quote_Type__c", "View Quote Type", 40),
        currency("View_Net_Amount__c", "View Net Amount"),
        text("View_Source_Status__c", "View Source Status", 40),
    ],
    "SBQQ__QuoteLine__c": [
        text("View_Key__c", "View Key", 20, external=True, unique=True),
        text("View_Parent_Line_Key__c", "View Parent Line Key", 20),
        text("View_Segment_Label__c", "View Segment Label", 40),
        number("View_Segment_Index__c", "View Segment Index", 4, 0),
        currency("View_List_Unit_Price__c", "View List Unit Price"),
        number("View_Discount_Pct__c", "View Discount Pct", 5, 2),
        currency("View_Net_Total__c", "View Net Total"),
        text("View_Unit__c", "View Unit", 40),
    ],
    "SBQQ__ProductFeature__c": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
    ],
    "SBQQ__ProductOption__c": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
    ],
    "SBQQ__BlockPrice__c": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
    ],
    "SBQQ__PriceRule__c": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
    ],
    "SBQQ__PriceCondition__c": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
    ],
    "SBQQ__PriceAction__c": [
        text("View_Key__c", "View Key", 80, external=True, unique=True),
    ],
    "Insertion_Order__c": [
        lookup("CPQ_Quote__c", "CPQ Quote", "SBQQ__Quote__c", "Insertion_Orders", "Insertion Orders"),
    ],
    "Flight__c": [
        lookup("CPQ_Quote_Line__c", "CPQ Quote Line", "SBQQ__QuoteLine__c", "Flights", "Flights"),
    ],
}


def field_xml(field: dict) -> str:
    name = field["name"]
    label = x(field["label"])
    kind = field["kind"]
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        f'<CustomField xmlns="{NS}">',
        f"    <fullName>{name}</fullName>",
    ]
    if kind == "checkbox":
        lines.append("    <defaultValue>false</defaultValue>")
    if kind == "text":
        if field["external"]:
            lines.append("    <externalId>true</externalId>")
        else:
            lines.append("    <externalId>false</externalId>")
    lines.append(f"    <label>{label}</label>")
    if kind == "text":
        lines.append(f"    <length>{field['length']}</length>")
        lines.append(f"    <required>{str(field['required']).lower()}</required>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Text</type>")
        lines.append(f"    <unique>{str(field['unique']).lower()}</unique>")
        if field["unique"]:
            lines.append("    <caseSensitive>false</caseSensitive>")
    elif kind == "lookup":
        lines.append("    <deleteConstraint>SetNull</deleteConstraint>")
        lines.append(f"    <referenceTo>{field['ref']}</referenceTo>")
        lines.append(f"    <relationshipLabel>{x(field['rel_label'])}</relationshipLabel>")
        lines.append(f"    <relationshipName>{field['rel']}</relationshipName>")
        lines.append("    <required>false</required>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Lookup</type>")
    elif kind == "picklist":
        lines.append("    <required>false</required>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Picklist</type>")
        lines.append("    <valueSet>")
        lines.append("        <restricted>true</restricted>")
        lines.append("        <valueSetDefinition>")
        lines.append("            <sorted>false</sorted>")
        for value in field["values"]:
            default = "true" if value == field["default"] else "false"
            lines.append("            <value>")
            lines.append(f"                <fullName>{x(value)}</fullName>")
            lines.append(f"                <default>{default}</default>")
            lines.append(f"                <label>{x(value)}</label>")
            lines.append("            </value>")
        lines.append("        </valueSetDefinition>")
        lines.append("    </valueSet>")
    elif kind == "currency":
        lines.append(f"    <precision>{field['precision']}</precision>")
        lines.append("    <required>false</required>")
        lines.append(f"    <scale>{field['scale']}</scale>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Currency</type>")
    elif kind == "number":
        lines.append(f"    <precision>{field['precision']}</precision>")
        lines.append("    <required>false</required>")
        lines.append(f"    <scale>{field['scale']}</scale>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Number</type>")
        lines.append("    <unique>false</unique>")
    elif kind == "date":
        lines.append("    <required>false</required>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Date</type>")
    elif kind == "datetime":
        lines.append("    <required>false</required>")
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>DateTime</type>")
    elif kind == "longtext":
        lines.append(f"    <length>{field['length']}</length>")
        lines.append("    <type>LongTextArea</type>")
        lines.append("    <visibleLines>5</visibleLines>")
    elif kind == "checkbox":
        lines.append("    <trackTrending>false</trackTrending>")
        lines.append("    <type>Checkbox</type>")
    else:
        raise SystemExit(f"unknown field kind {kind}")
    lines.append("</CustomField>")
    return "\n".join(lines)


def object_xml(api: str, spec: dict) -> str:
    display, name_label = spec["autonumber"]
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<CustomObject xmlns="{NS}">
    <deploymentStatus>Deployed</deploymentStatus>
    <description>{x(spec["description"])}</description>
    <enableActivities>true</enableActivities>
    <enableHistory>false</enableHistory>
    <enableReports>true</enableReports>
    <enableSearch>true</enableSearch>
    <externalSharingModel>Private</externalSharingModel>
    <label>{x(spec["label"])}</label>
    <nameField>
        <displayFormat>{display}</displayFormat>
        <label>{x(name_label)}</label>
        <type>AutoNumber</type>
    </nameField>
    <pluralLabel>{x(spec["plural"])}</pluralLabel>
    <sharingModel>ReadWrite</sharingModel>
</CustomObject>"""


def tab_xml() -> str:
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<CustomTab xmlns="{NS}">
    <customObject>true</customObject>
    <motif>Custom20: Airplane</motif>
</CustomTab>"""


def app_xml() -> str:
    tabs = [
        "standard-home",
        "standard-Account",
        "standard-Opportunity",
        "standard-Quote",
        "Insertion_Order__c",
        "Flight__c",
        "Delivery_Daily__c",
        "Programmatic_Deal__c",
        "Agent_Run_Log__c",
        "Invoice__c",
        "Payment__c",
        "Agency_Relationship__c",
    ]
    tab_xml_bits = "\n".join(f"    <tabs>{t}</tabs>" for t in tabs)
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<CustomApplication xmlns="{NS}">
    <brand>
        <headerColor>#0B3A5B</headerColor>
        <shouldOverrideOrgTheme>false</shouldOverrideOrgTheme>
    </brand>
    <description>Fictional View ad-sales workspace.</description>
    <formFactors>Small</formFactors>
    <formFactors>Large</formFactors>
    <isNavAutoTempTabsDisabled>false</isNavAutoTempTabsDisabled>
    <isNavPersonalizationDisabled>false</isNavPersonalizationDisabled>
    <label>View Ad Sales</label>
    <navType>Standard</navType>
    {tab_xml_bits}
    <uiType>Lightning</uiType>
</CustomApplication>"""


def perm_set(name: str, label: str, description: str, objects: dict, field_map: dict, editable_objects: set[str], delete_objects: set[str], tabs: set[str], classes: list[str] | None = None, flows: list[str] | None = None) -> str:
    obj_bits = []
    for obj in objects:
        edit = obj in editable_objects
        delete = obj in delete_objects
        obj_bits.append(
            f"""    <objectPermissions>
        <allowCreate>{str(edit).lower()}</allowCreate>
        <allowDelete>{str(delete).lower()}</allowDelete>
        <allowEdit>{str(edit).lower()}</allowEdit>
        <allowRead>true</allowRead>
        <modifyAllRecords>false</modifyAllRecords>
        <object>{obj}</object>
        <viewAllRecords>true</viewAllRecords>
    </objectPermissions>"""
        )
    field_bits = []
    for obj, fields in field_map.items():
        edit = obj in editable_objects
        for field in fields:
            field_bits.append(
                f"""    <fieldPermissions>
        <editable>{str(edit).lower()}</editable>
        <field>{obj}.{field["name"]}</field>
        <readable>true</readable>
    </fieldPermissions>"""
            )
    tab_bits = []
    for obj in sorted(tabs):
        tab_bits.append(
            f"""    <tabSettings>
        <tab>{obj}</tab>
        <visibility>Visible</visibility>
    </tabSettings>"""
        )
    app = ""
    if name == "View_Ad_Sales":
        app = """    <applicationVisibilities>
        <application>View_Ad_Sales</application>
        <visible>true</visible>
    </applicationVisibilities>
"""
    class_bits = []
    for class_name in classes or []:
        class_bits.append(
            f"""    <classAccesses>
        <apexClass>{class_name}</apexClass>
        <enabled>true</enabled>
    </classAccesses>"""
        )
    flow_bits = []
    for flow_name in flows or []:
        flow_bits.append(
            f"""    <flowAccesses>
        <enabled>true</enabled>
        <flow>{flow_name}</flow>
    </flowAccesses>"""
        )
    access = ""
    if class_bits or flow_bits:
        access = "\n".join(class_bits + flow_bits) + "\n"
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<PermissionSet xmlns="{NS}">
{app}{access}    <description>{x(description)}</description>
    <hasActivationRequired>false</hasActivationRequired>
    <label>{x(label)}</label>
{chr(10).join(field_bits)}
{chr(10).join(obj_bits)}
{chr(10).join(tab_bits)}
</PermissionSet>"""


def assert_unique_relationships() -> None:
    seen: dict[tuple[str, str], str] = {}
    groups = [(MAIN, {**{k: v["fields"] for k, v in CUSTOM.items()}, **STANDARD}), (CPQ, CPQ_FIELDS)]
    for _base, group in groups:
        for obj, fields in group.items():
            for field in fields:
                if field["kind"] != "lookup":
                    continue
                parent = field["ref"]
                rel = field["rel"]
                owner = f"{obj}.{field['name']}"
                prev = seen.get((parent, rel))
                if prev:
                    raise SystemExit(f"Duplicate relationship {rel} on {parent}: {prev} and {owner}")
                seen[(parent, rel)] = owner


def main() -> None:
    assert_unique_relationships()
    for api, spec in CUSTOM.items():
        write(MAIN / "objects" / api / f"{api}.object-meta.xml", object_xml(api, spec))
        for field in spec["fields"]:
            write(MAIN / "objects" / api / "fields" / f"{field['name']}.field-meta.xml", field_xml(field))
        write(MAIN / "tabs" / f"{api}.tab-meta.xml", tab_xml())
    for api, fields in STANDARD.items():
        for field in fields:
            write(MAIN / "objects" / api / "fields" / f"{field['name']}.field-meta.xml", field_xml(field))
    for api, fields in CPQ_FIELDS.items():
        for field in fields:
            write(CPQ / "objects" / api / "fields" / f"{field['name']}.field-meta.xml", field_xml(field))
    write(MAIN / "applications" / "View_Ad_Sales.app-meta.xml", app_xml())

    apex_classes = ["ViewAgentRunLogger", "ViewPacingService", "ViewPricingService", "ViewRateCardLookup"]
    flows = ["View_Record_Agent_Run"]
    custom_objects = list(CUSTOM)
    standard_objects = ["Account", "Contact", "Lead", "Campaign", "CampaignMember", "Opportunity", "Product2", "Pricebook2", "Quote", "Case"]
    # PricebookEntry is not permissioned the same way; field perms still apply and object perm is allowed.
    all_objects = custom_objects + standard_objects
    tab_names = set(custom_objects)
    main_fields = {api: spec["fields"] for api, spec in CUSTOM.items()}
    main_fields.update(STANDARD)
    sales_edit = set(all_objects)
    sales_delete = set(custom_objects)
    write(
        MAIN / "permissionsets" / "View_Ad_Sales.permissionset-meta.xml",
        perm_set(
            "View_Ad_Sales",
            "View Ad Sales",
            "Read and edit View ad-sales records. Does not grant Modify All Data.",
            {obj: None for obj in all_objects},
            main_fields,
            sales_edit,
            sales_delete,
            tab_names,
            apex_classes,
            flows,
        ),
    )
    integration_edit = {
        "Agent_Run_Log__c",
        "Delivery_Daily__c",
        "Flight__c",
        "Insertion_Order__c",
        "Programmatic_Deal__c",
        "Invoice__c",
        "Payment__c",
    }
    write(
        MAIN / "permissionsets" / "View_Integration.permissionset-meta.xml",
        perm_set(
            "View_Integration",
            "View Integration",
            "API-style access for the MCP Salesforce backend and the ingestion mirror. Create and edit integration objects; read the rest.",
            {obj: None for obj in all_objects},
            main_fields,
            integration_edit,
            set(),
            tab_names,
            apex_classes,
            flows,
        ),
    )
    cpq_objects = ["SBQQ__Quote__c", "SBQQ__QuoteLine__c", "SBQQ__ProductFeature__c", "SBQQ__ProductOption__c", "SBQQ__BlockPrice__c", "SBQQ__PriceRule__c", "SBQQ__PriceCondition__c", "SBQQ__PriceAction__c", "Insertion_Order__c", "Flight__c"]
    write(
        CPQ / "permissionsets" / "View_CPQ_Slice.permissionset-meta.xml",
        perm_set(
            "View_CPQ_Slice",
            "View CPQ Slice",
            "Field access for the CPQ external ids and the CPQ quote lookup. Deploy only where Salesforce CPQ (SBQQ) is installed.",
            {obj: None for obj in cpq_objects},
            CPQ_FIELDS,
            set(cpq_objects),
            set(),
            set(),
        ),
    )
    print("metadata written")


if __name__ == "__main__":
    main()
