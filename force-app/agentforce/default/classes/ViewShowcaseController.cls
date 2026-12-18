/**
 * Live state + persona chat for the View Agentforce Showcase LWC.
 *
 * Left pane chat is Salesforce-native: messages are routed through the same Apex actions the
 * agents use (hand_to_seller, list_open_handoffs, reply_to_handoff, ViewOpsPacing, ViewOpsForecast).
 * Showcase replies are formatted for the video desk: clean numbers, human status labels, no
 * internal/dev action names. All amounts and accounts are fictional demo data.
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
        @AuraEnabled public String pacingAggregate;
        @AuraEnabled public String pacingFlights;
        @AuraEnabled public Decimal pacingPct;
        @AuraEnabled public String pacingPctLabel;
        @AuraEnabled public String paceLabel;
        @AuraEnabled public String paceLabelHuman;
        @AuraEnabled public String forecastSummary;
        @AuraEnabled public String forecastQuarter;
        @AuraEnabled public Decimal commitAmount;
        @AuraEnabled public Decimal quotaAmount;
        @AuraEnabled public String commitLabel;
        @AuraEnabled public String quotaLabel;
        @AuraEnabled public Decimal attainmentPct;
        @AuraEnabled public String attainmentLabel;
        @AuraEnabled public String forecastState;
        @AuraEnabled public String forecastStateHuman;
        @AuraEnabled public String cpmMarginOutlook;
        @AuraEnabled public Datetime refreshedAt;
        @AuraEnabled public String note;
    }

    public class QuoteRow {
        @AuraEnabled public String name;
        @AuraEnabled public String status;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String amountLabel;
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

        // Isolate feed reads so a flaky pacing/forecast call never blanks the whole desk.
        try {
            applyPacing(state, ViewOpsPacing.one(new ViewOpsPacing.Req()));
        } catch (Exception e) {
            state.pacingSummary = 'Pacing feed temporarily unavailable.';
            state.pacingFlights = '';
            state.paceLabelHuman = 'Unavailable';
        }
        try {
            ViewOpsForecast.Req forecastReq = new ViewOpsForecast.Req();
            forecastReq.quarter = DEMO_QUARTER;
            applyForecast(state, ViewOpsForecast.one(forecastReq));
        } catch (Exception e) {
            state.forecastSummary = 'Forecast feed temporarily unavailable.';
            state.forecastQuarter = DEMO_QUARTER;
            state.forecastStateHuman = 'Unavailable';
        }
        return state;
    }

    @AuraEnabled
    public static ChatResult sendMessage(String persona, String message) {
        ChatResult out = new ChatResult();
        out.persona = String.isBlank(persona) ? 'buyer' : persona.trim().toLowerCase();
        String text = message == null ? '' : message.trim();
        if (String.isBlank(text)) {
            out.reply = 'Type a message to continue the live showcase.';
            out.state = safeLiveState();
            return out;
        }

        try {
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
        } catch (Exception e) {
            out.reply =
                'That live action hit a temporary error. Try again, or switch persona and retry. ' +
                '(Showcase kept the last known desk state.)';
        }
        if (String.isBlank(out.reply)) {
            out.reply = 'No reply was produced for that turn. Try the suggested prompt again.';
        }
        out.reply = sanitizePublic(out.reply);
        out.state = safeLiveState();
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
        return safeLiveState();
    }

    static LiveState safeLiveState() {
        try {
            return getLiveState();
        } catch (Exception e) {
            LiveState fallback = new LiveState();
            fallback.accountLabel = DEMO_ACCOUNT_LABEL;
            fallback.accountKey = DEMO_ACCOUNT_KEY;
            fallback.quotes = new List<QuoteRow>();
            fallback.handoffs = new List<HandoffRow>();
            fallback.refreshedAt = Datetime.now();
            fallback.note = 'Example data. Live feeds temporarily unavailable.';
            return fallback;
        }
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
        if (lower.contains('list') || lower.contains('price') || lower.contains('quote') || lower.contains('cpm')) {
            out.reply =
                'For ' +
                DEMO_ACCOUNT_LABEL +
                ' (example data): list CTV is $42.00 CPM. ' +
                'To create a live handoff, ask for a custom package at $20 CPM, then switch to Seller.';
            return out;
        }
        out.reply =
            'Try "Can I get CTV at $20 CPM for a custom package?" to open a handoff, ' +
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
        out.reply = showcasePacingReply(res);
        return out;
    }

    static ChatResult handleRevOps(String text, ChatResult out) {
        ViewOpsForecast.Req r = new ViewOpsForecast.Req();
        r.quarter = DEMO_QUARTER;
        ViewOpsForecast.Res res = ViewOpsForecast.one(r);
        out.reply = showcaseForecastReply(res);
        return out;
    }

    static void applyPacing(LiveState state, ViewOpsPacing.Res pacing) {
        if (pacing == null) {
            return;
        }
        state.pacingPct = pacing.pacingPct;
        state.pacingPctLabel = pctLabel(pacing.pacingPct);
        state.paceLabel = pacing.paceLabel;
        state.paceLabelHuman = humanStatus(pacing.paceLabel);
        state.pacingFlights = formatFlightBlock(pacing.flightSummaries);
        state.pacingAggregate = showcasePacingAggregate(pacing);
        state.pacingSummary = showcasePacingReply(pacing);
    }

    static void applyForecast(LiveState state, ViewOpsForecast.Res forecast) {
        if (forecast == null) {
            return;
        }
        state.forecastQuarter = String.isBlank(forecast.quarter) ? DEMO_QUARTER : forecast.quarter;
        state.commitAmount = forecast.commitAmount;
        state.quotaAmount = forecast.quotaAmount;
        state.commitLabel = moneyLabel(forecast.commitAmount);
        state.quotaLabel = moneyLabel(forecast.quotaAmount);
        state.attainmentPct = forecast.attainmentPct;
        state.attainmentLabel = pctLabel(forecast.attainmentPct);
        state.forecastState = forecast.forecastState;
        state.forecastStateHuman = humanStatus(forecast.forecastState);
        state.cpmMarginOutlook = sanitizePublic(showcaseCpmOutlook(forecast));
        state.forecastSummary = showcaseForecastReply(forecast);
    }

    /** Short aggregate line for the right-hand pacing card (no flight dump). */
    static String showcasePacingAggregate(ViewOpsPacing.Res res) {
        if (res == null || res.found != true) {
            return 'No active CTV/Display delivery rows on file yet.';
        }
        String line =
            'Delivered ' +
            intLabel(res.deliveredImpressions) +
            ' of ' +
            intLabel(res.expectedImpressions) +
            ' expected impressions';
        if (res.shortfallImpressions != null && res.shortfallImpressions > 0) {
            line += ' · ' + intLabel(res.shortfallImpressions) + ' shortfall';
        }
        return line;
    }

    /** Crisp Ad Ops chat copy: overall % plus a short flight list. */
    static String showcasePacingReply(ViewOpsPacing.Res res) {
        if (res == null || res.found != true) {
            return 'No active CTV/Display delivery rows are on file yet for this showcase account.';
        }
        List<String> parts = new List<String>();
        parts.add(
            'Active CTV & Display pacing: ' +
            pctLabel(res.pacingPct) +
            ' (' +
            humanStatus(res.paceLabel) +
            '). ' +
            showcasePacingAggregate(res) +
            '.'
        );
        String flights = formatFlightBlock(res.flightSummaries);
        if (String.isNotBlank(flights)) {
            parts.add('Flights:\n' + flights);
        }
        if (res.shortfallImpressions != null && res.shortfallImpressions > 0) {
            parts.add('Offer in-kind bonus impressions only; no credit amount.');
        } else {
            parts.add('No combined make-good needed on this read.');
        }
        return String.join(parts, '\n');
    }

    /** Headline totals + top few reps — never a raw 12-row wall of floats. */
    static String showcaseForecastReply(ViewOpsForecast.Res res) {
        if (res == null || res.found != true) {
            return 'No Q2 forecast snapshot is on file yet for the View team.';
        }
        String quarter = String.isBlank(res.quarter) ? DEMO_QUARTER : res.quarter;
        List<String> parts = new List<String>();
        parts.add(
            'Team RevOps forecast for ' +
            quarter +
            ': commit ' +
            moneyLabel(res.commitAmount) +
            ', best case ' +
            moneyLabel(res.bestCaseAmount) +
            ', actual ' +
            moneyLabel(res.actualAmount) +
            ', quota ' +
            moneyLabel(res.quotaAmount) +
            '. Attainment ' +
            pctLabel(res.attainmentPct) +
            '; commit covers ' +
            pctLabel(res.commitCoveragePct) +
            ' of quota (' +
            humanStatus(res.forecastState) +
            ').'
        );
        String topReps = topTeamLines(res.teamSummaries, 4);
        if (String.isNotBlank(topReps)) {
            parts.add('Top reps:\n' + topReps);
        }
        parts.add(showcaseCpmOutlook(res));
        return String.join(parts, '\n');
    }

    static String showcaseCpmOutlook(ViewOpsForecast.Res res) {
        if (res == null || res.commitCoveragePct == null) {
            return 'CPM/margin outlook: no quota coverage yet; keep list and floor discipline on open pipeline.';
        }
        if (res.forecastState == 'at risk') {
            return 'CPM/margin outlook: commit is below the coverage bar — protect rate-card CPM on open pipeline.';
        }
        return 'CPM/margin outlook: commit coverage is on track versus quota; keep list and floor discipline.';
    }

    static String formatFlightBlock(String raw) {
        if (String.isBlank(raw)) {
            return '';
        }
        List<String> out = new List<String>();
        for (String line : raw.split('\n')) {
            if (String.isBlank(line)) {
                continue;
            }
            String cleaned = line
                .replace('(behind)', '(Behind)')
                .replace('(on_track)', '(On Track)')
                .replace('(ahead)', '(Ahead)')
                .replace('(not_started)', '(Not Started)')
                .replace('(unknown)', '(Unknown)');
            out.add(cleaned);
            if (out.size() >= 8) {
                break;
            }
        }
        return String.join(out, '\n');
    }

    static String topTeamLines(String teamSummaries, Integer maxLines) {
        if (String.isBlank(teamSummaries)) {
            return '';
        }
        List<String> out = new List<String>();
        for (String line : teamSummaries.split('\n')) {
            if (String.isBlank(line)) {
                continue;
            }
            out.add(sanitizePublic(reformatTeamLine(line)));
            if (out.size() >= maxLines) {
                break;
            }
        }
        return String.join(out, '\n');
    }

    /** Rewrite a team line's raw decimals into money labels and human status. */
    static String reformatTeamLine(String line) {
        String s = line;
        // Replace long decimal runs after known keywords.
        s = replaceAmountAfter(s, 'commit ');
        s = replaceAmountAfter(s, 'best ');
        s = replaceAmountAfter(s, 'actual ');
        s = replaceAmountAfter(s, 'quota ');
        s = s.replace('(at risk)', '(At Risk)')
            .replace('(on track)', '(On Track)')
            .replace('(unknown)', '(Unknown)');
        return s;
    }

    static String replaceAmountAfter(String line, String marker) {
        Integer idx = line.indexOf(marker);
        if (idx < 0) {
            return line;
        }
        Integer start = idx + marker.length();
        Integer endIdx = start;
        while (endIdx < line.length()) {
            String ch = line.substring(endIdx, endIdx + 1);
            if ((ch >= '0' && ch <= '9') || ch == '.' || ch == '-') {
                endIdx++;
            } else {
                break;
            }
        }
        if (endIdx <= start) {
            return line;
        }
        String raw = line.substring(start, endIdx);
        try {
            Decimal value = Decimal.valueOf(raw);
            return line.substring(0, start) + moneyLabel(value) + line.substring(endIdx);
        } catch (Exception e) {
            return line;
        }
    }

    static String sanitizePublic(String text) {
        if (String.isBlank(text)) {
            return text;
        }
        String s = text;
        s = s.replace(
            'Use reply_to_handoff with the Handoff Reference ID to approve or reply. Product code is not required to list these.',
            'Approve or reply with the Handoff Reference ID.'
        );
        s = s.replace(
            'View Buyer Desk check_seller_reply will now return the seller reply.',
            'The buyer can now check handoff status for this reply.'
        );
        s = s.replace('Seed showcase delivery with scripts/demo/seed_showcase.py or name a line key.', '');
        s = s.replace('Seed with scripts/demo/seed_showcase.py or name a rep key.', '');
        s = s.replace(
            'the credit action is not built and needs Raghu OK. Any dollar figure must come from price_lines or an invoice already issued.',
            'credits are not computed here.'
        );
        s = s.replace(
            'Credit and refund amounts are not computed here: the credit action is not built and needs Raghu OK.',
            'Credit and refund amounts are not computed here.'
        );
        s = s.replace('(use price_lines for any number; no margin is computed here).', '');
        s = s.replace('use price_lines for any number; no margin is computed here', 'no margin figure is invented here');
        s = s.replace('via get_rate_card and price_lines ', '');
        s = s.replace('from price_lines.', 'from the priced rate card.');
        s = s.replace('from price_lines', 'from the priced rate card');
        s = s.replace('price_lines', 'the priced rate card');
        s = s.replace('get_rate_card', 'the rate card');
        s = s.replace('reply_to_handoff', 'Approve handoff');
        s = s.replace('check_seller_reply', 'handoff status');
        s = s.replace('hand_to_seller', 'handoff');
        s = s.replace('list_open_handoffs', 'open handoffs');
        s = s.replaceAll('\\s{2,}', ' ').trim();
        return s;
    }

    static String humanStatus(String raw) {
        if (String.isBlank(raw)) {
            return 'Unknown';
        }
        String key = raw.trim().toLowerCase().replace(' ', '_');
        if (key == 'at_risk' || key == 'at-risk') {
            return 'At Risk';
        }
        if (key == 'on_track' || key == 'on-track' || key == 'ontrack') {
            return 'On Track';
        }
        if (key == 'not_started' || key == 'not-started') {
            return 'Not Started';
        }
        if (key == 'behind') {
            return 'Behind';
        }
        if (key == 'ahead') {
            return 'Ahead';
        }
        if (key == 'unknown') {
            return 'Unknown';
        }
        // Title-case simple words already spaced.
        if (raw.contains(' ')) {
            return raw;
        }
        return raw.substring(0, 1).toUpperCase() + raw.substring(1);
    }

    static String moneyLabel(Decimal value) {
        if (value == null) {
            return '—';
        }
        Decimal abs = value.abs();
        String sign = value < 0 ? '-' : '';
        if (abs >= 1000000) {
            return sign + '$' + (abs / 1000000).setScale(2, RoundingMode.HALF_UP) + 'M';
        }
        if (abs >= 1000) {
            return sign + '$' + (abs / 1000).setScale(0, RoundingMode.HALF_UP) + 'K';
        }
        return sign + '$' + String.valueOf(abs.setScale(2, RoundingMode.HALF_UP));
    }

    static String formatWithCommas(Decimal whole) {
        String digits = String.valueOf(whole.longValue());
        String out = '';
        Integer count = 0;
        for (Integer i = digits.length() - 1; i >= 0; i--) {
            out = digits.substring(i, i + 1) + out;
            count++;
            if (count == 3 && i > 0) {
                out = ',' + out;
                count = 0;
            }
        }
        return out;
    }

    static String pctLabel(Decimal value) {
        if (value == null) {
            return '—';
        }
        return String.valueOf(value.setScale(1, RoundingMode.HALF_UP)) + '%';
    }

    static String intLabel(Integer value) {
        if (value == null) {
            return '0';
        }
        return formatWithCommas(Decimal.valueOf(value));
    }

    static List<QuoteRow> loadQuotes() {
        List<QuoteRow> rows = new List<QuoteRow>();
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
                row.amountLabel = moneyLabel(row.amount);
                rows.add(row);
            }
        } catch (Exception e) {
            // Quotes object may be unavailable; fall through to the demo row.
        }
        if (rows.isEmpty()) {
            rows.add(demoQuote());
        }
        return rows;
    }

    static QuoteRow demoQuote() {
        QuoteRow demo = new QuoteRow();
        demo.name = 'Acura CTV Q2';
        demo.status = 'Draft';
        demo.amount = 84000;
        demo.amountLabel = moneyLabel(demo.amount);
        return demo;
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
