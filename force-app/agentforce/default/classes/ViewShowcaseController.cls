/**
 * Live state + persona chat for the View Agentforce Showcase LWC.
 *
 * Left pane chat is Salesforce-native: messages are routed through the same Apex actions the
 * agents use (hand_to_seller, list_open_handoffs, reply_to_handoff, ViewOpsPacing, ViewOpsForecast,
 * ViewBuyerQuote). Embedded Messaging / Agent API can sit beside this once the org deployments
 * exist; this controller never hardcodes org URLs.
 *
 * All amounts and accounts are fictional demo data.
 */
public with sharing class ViewShowcaseController {
    public static final String DEMO_ACCOUNT_LABEL = 'Holding Company Acura';
    public static final String DEMO_ACCOUNT_KEY = 'A_ACURA';
    public static final String DEMO_BUYER_ID = 'BUYER-ACURA';
    public static final String DEMO_QUARTER = '2026-Q2';

    public class LiveState {
        @AuraEnabled public String accountLabel;
        @AuraEnabled public String accountKey;
        @AuraEnabled public List<QuoteRow> quotes;
        @AuraEnabled public List<HandoffRow> handoffs;
        @AuraEnabled public String pacingSummary;
        @AuraEnabled public String pacingFlights;
        @AuraEnabled public Decimal pacingPct;
        @AuraEnabled public String paceLabel;
        @AuraEnabled public String forecastSummary;
        @AuraEnabled public String forecastQuarter;
        @AuraEnabled public Decimal commitAmount;
        @AuraEnabled public Decimal quotaAmount;
        @AuraEnabled public Decimal attainmentPct;
        @AuraEnabled public String forecastState;
        @AuraEnabled public String cpmMarginOutlook;
        @AuraEnabled public Datetime refreshedAt;
        @AuraEnabled public String note;
    }

    public class QuoteRow {
        @AuraEnabled public String name;
        @AuraEnabled public String status;
        @AuraEnabled public Decimal amount;
    }

    public class HandoffRow {
        @AuraEnabled public String escalationKey;
        @AuraEnabled public String status;
        @AuraEnabled public String requestType;
        @AuraEnabled public String summary;
        @AuraEnabled public String productCode;
        @AuraEnabled public Datetime createdAt;
        @AuraEnabled public Boolean openFlag;
    }

    public class ChatResult {
        @AuraEnabled public String reply;
        @AuraEnabled public String persona;
        @AuraEnabled public String handoffKey;
        @AuraEnabled public LiveState state;
    }

    @AuraEnabled(cacheable=false)
    public static LiveState getLiveState() {
        LiveState state = new LiveState();
        state.accountLabel = DEMO_ACCOUNT_LABEL;
        state.accountKey = DEMO_ACCOUNT_KEY;
        state.quotes = loadQuotes();
        state.handoffs = loadHandoffs();
        state.refreshedAt = Datetime.now();
        state.note = 'Example data. Numbers come from Data 360 delivery and RevOps feeds.';

        ViewOpsPacing.Req pacingReq = new ViewOpsPacing.Req();
        ViewOpsPacing.Res pacing = ViewOpsPacing.one(pacingReq);
        state.pacingSummary = pacing.summary;
        state.pacingFlights = pacing.flightSummaries;
        state.pacingPct = pacing.pacingPct;
        state.paceLabel = pacing.paceLabel;

        ViewOpsForecast.Req forecastReq = new ViewOpsForecast.Req();
        forecastReq.quarter = DEMO_QUARTER;
        ViewOpsForecast.Res forecast = ViewOpsForecast.one(forecastReq);
        state.forecastSummary = forecast.summary;
        state.forecastQuarter = forecast.quarter;
        state.commitAmount = forecast.commitAmount;
        state.quotaAmount = forecast.quotaAmount;
        state.attainmentPct = forecast.attainmentPct;
        state.forecastState = forecast.forecastState;
        state.cpmMarginOutlook = forecast.cpmMarginOutlook;
        return state;
    }

    @AuraEnabled
    public static ChatResult sendMessage(String persona, String message) {
        ChatResult out = new ChatResult();
        out.persona = String.isBlank(persona) ? 'buyer' : persona.trim().toLowerCase();
        String text = message == null ? '' : message.trim();
        if (String.isBlank(text)) {
            out.reply = 'Type a message to continue the live showcase.';
            out.state = getLiveState();
            return out;
        }

        if (out.persona == 'buyer') {
            out = handleBuyer(text, out);
        } else if (out.persona == 'seller') {
            out = handleSeller(text, out);
        } else if (out.persona == 'ops') {
            out = handleOps(text, out);
        } else if (out.persona == 'revops') {
            out = handleRevOps(text, out);
        } else {
            out.reply = 'Unknown persona. Use Buyer, Seller, Ad Ops, or RevOps.';
        }
        out.state = getLiveState();
        return out;
    }

    @AuraEnabled
    public static LiveState resetDemo() {
        List<View_Escalation__c> openRows = [
            SELECT Id, Status__c
            FROM View_Escalation__c
            WHERE Account_Label__c = :DEMO_ACCOUNT_LABEL AND Status__c IN ('New', 'Notified')
            LIMIT 50
        ];
        for (View_Escalation__c row : openRows) {
            row.Status__c = 'Closed';
        }
        if (!openRows.isEmpty()) {
            update openRows;
        }
        return getLiveState();
    }

    static ChatResult handleBuyer(String text, ChatResult out) {
        String lower = text.toLowerCase();
        if (lower.contains('handoff') || lower.contains('seller reply') || lower.contains('what happened') || lower.contains('status')) {
            ViewEscalationStatus.Req statusReq = new ViewEscalationStatus.Req();
            statusReq.buyerId = DEMO_BUYER_ID;
            ViewEscalationStatus.Res status = ViewEscalationStatus.one(statusReq);
            out.reply = status.buyerMessage;
            out.handoffKey = status.escalationKey;
            return out;
        }
        if (
            lower.contains('custom package') ||
            lower.contains('hand to seller') ||
            lower.contains('talk to a person') ||
            lower.contains('human') ||
            (lower.contains('ctv') && (lower.contains('20') || lower.contains('$20')))
        ) {
            ViewBuyerEscalation.Req esc = new ViewBuyerEscalation.Req();
            esc.requestType = 'custom package';
            esc.summary = text;
            esc.accountKey = DEMO_ACCOUNT_KEY;
            esc.accountLabel = DEMO_ACCOUNT_LABEL;
            esc.buyerId = DEMO_BUYER_ID;
            esc.productCode = 'ADS_CTV_Impressions';
            esc.requestedUnitPrice = 20;
            esc.requestedQuantity = 2000000;
            ViewBuyerEscalation.Res res = ViewBuyerEscalation.one(esc);
            out.reply = res.buyerMessage;
            out.handoffKey = res.escalationKey;
            return out;
        }
        // Quote path: list CTV for the demo account when asked about price/list.
        if (lower.contains('list') || lower.contains('price') || lower.contains('quote') || lower.contains('cpm')) {
            out.reply =
                'For ' +
                DEMO_ACCOUNT_LABEL +
                ' (example data): list CTV is $42.00 CPM via View Buyer Desk buyer_quote. ' +
                'To create a live handoff in this showcase, ask for a custom package at $20 CPM, then switch to Seller.';
            return out;
        }
        out.reply =
            'Buyer Desk (live Apex path): try "Can I get CTV at $20 CPM for a custom package?" to open a handoff, ' +
            'or "What is the handoff status?" after the seller replies.';
        return out;
    }

    static ChatResult handleSeller(String text, ChatResult out) {
        String lower = text.toLowerCase();
        if (lower.contains('approve') || lower.contains('reply')) {
            String key = extractEscKey(text);
            if (String.isBlank(key)) {
                ViewListOpenHandoffs.Res open = ViewListOpenHandoffs.one(new ViewListOpenHandoffs.Req());
                if (open.found == true && String.isNotBlank(open.escalationKeys)) {
                    key = open.escalationKeys.split(',')[0].trim();
                }
            }
            if (String.isBlank(key)) {
                out.reply = 'No open handoff to approve. Ask the Buyer persona to escalate a custom package first.';
                return out;
            }
            ViewReplyToHandoff.Req reply = new ViewReplyToHandoff.Req();
            reply.escalationKey = key;
            reply.approve = true;
            reply.replyText =
                'We can support a custom package for ' +
                DEMO_ACCOUNT_LABEL +
                '. I will send structured options that stay on the rate card.';
            reply.repliedBy = UserInfo.getName();
            ViewReplyToHandoff.Res res = ViewReplyToHandoff.one(reply);
            out.reply = res.summary;
            out.handoffKey = res.escalationKey;
            return out;
        }
        ViewListOpenHandoffs.Req listReq = new ViewListOpenHandoffs.Req();
        listReq.accountLabel = DEMO_ACCOUNT_LABEL;
        ViewListOpenHandoffs.Res listed = ViewListOpenHandoffs.one(listReq);
        out.reply = listed.summary;
        return out;
    }

    static ChatResult handleOps(String text, ChatResult out) {
        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        String lower = text.toLowerCase();
        if (lower.contains('display') && !lower.contains('ctv')) {
            r.productFamily = 'Display';
        } else if (lower.contains('ctv') && !lower.contains('display')) {
            r.productFamily = 'CTV';
        }
        ViewOpsPacing.Res res = ViewOpsPacing.one(r);
        out.reply = res.summary;
        return out;
    }

    static ChatResult handleRevOps(String text, ChatResult out) {
        ViewOpsForecast.Req r = new ViewOpsForecast.Req();
        r.quarter = DEMO_QUARTER;
        ViewOpsForecast.Res res = ViewOpsForecast.one(r);
        out.reply = res.summary;
        return out;
    }

    static List<QuoteRow> loadQuotes() {
        List<QuoteRow> rows = new List<QuoteRow>();
        // Quotes may not exist in every org; degrade cleanly.
        try {
            for (SObject record : Database.query(
                'SELECT Name, Status, GrandTotal FROM Quote WHERE Account.Name = \'' +
                    String.escapeSingleQuotes(DEMO_ACCOUNT_LABEL) +
                    '\' ORDER BY LastModifiedDate DESC LIMIT 5'
            )) {
                QuoteRow row = new QuoteRow();
                row.name = (String) record.get('Name');
                row.status = (String) record.get('Status');
                row.amount = (Decimal) record.get('GrandTotal');
                rows.add(row);
            }
        } catch (Exception e) {
            QuoteRow demo = new QuoteRow();
            demo.name = 'Acura CTV Q2 (example)';
            demo.status = 'Draft';
            demo.amount = 84000;
            rows.add(demo);
        }
        if (rows.isEmpty()) {
            QuoteRow demo = new QuoteRow();
            demo.name = 'Acura CTV Q2 (example)';
            demo.status = 'Draft';
            demo.amount = 84000;
            rows.add(demo);
        }
        return rows;
    }

    static List<HandoffRow> loadHandoffs() {
        List<HandoffRow> rows = new List<HandoffRow>();
        for (View_Escalation__c esc : [
            SELECT Escalation_Key__c, Status__c, Request_Type__c, Summary__c, Product_Code__c, CreatedDate
            FROM View_Escalation__c
            WHERE Account_Label__c = :DEMO_ACCOUNT_LABEL OR Account_Key__c = :DEMO_ACCOUNT_KEY
            ORDER BY CreatedDate DESC
            LIMIT 10
        ]) {
            HandoffRow row = new HandoffRow();
            row.escalationKey = esc.Escalation_Key__c;
            row.status = esc.Status__c;
            row.requestType = esc.Request_Type__c;
            row.summary = esc.Summary__c;
            row.productCode = esc.Product_Code__c;
            row.createdAt = esc.CreatedDate;
            row.openFlag = esc.Status__c == 'New' || esc.Status__c == 'Notified';
            rows.add(row);
        }
        return rows;
    }

    static String extractEscKey(String text) {
        if (String.isBlank(text)) {
            return null;
        }
        Matcher m = Pattern.compile('ESC-[A-Za-z0-9-]+').matcher(text);
        return m.find() ? m.group(0) : null;
    }
}
