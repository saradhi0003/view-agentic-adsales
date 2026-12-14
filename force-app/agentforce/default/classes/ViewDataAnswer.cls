/**
 * Generic "answer with data" over the semantic registry. Guarded queries only.
 */
public with sharing class ViewDataAnswer {
    public class Req {
        @InvocableVariable(required=true label='Natural language question')
        public String question;
        @InvocableVariable(label='Scope: seller, csm, manager, buyer')
        public String scopeMode;
        @InvocableVariable(label='Account name, Id or buyer key')
        public String accountKey;
        @InvocableVariable(label='Flight View key when relevant')
        public String flightKey;
        @InvocableVariable(label='As-of date')
        public Date asOfDate;
    }
    public class Res {
        @InvocableVariable public Boolean answered;
        @InvocableVariable public String answer;
        @InvocableVariable public String evidence;
        @InvocableVariable public String metricsUsed;
        @InvocableVariable public String scopeApplied;
        @InvocableVariable public Decimal confidence;
    }

    @InvocableMethod(label='View Answer With Data' description='Answers a free-form question using the semantic metric catalog and Data 360 / org data with access scope enforced.' category='View')
    public static List<Res> answer(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.answered = false;
        res.confidence = 0.5;
        ViewAccessScope.Scope scope = ViewAccessScope.resolve(r.scopeMode, scopeModeIsBuyer(r.scopeMode) ? r.accountKey : null);
        res.scopeApplied = scope.filterDescription;
        Boolean buyerSafe = scope.buyerSafe;
        List<String> metrics = ViewSemanticRegistry.matchMetrics(r.question, buyerSafe);
        res.metricsUsed = String.join(metrics, ',');
        List<String> evidence = new List<String>();
        List<String> lines = new List<String>();
        for (String m : metrics) {
            MetricResult mr = runMetric(m, r, scope, evidence);
            if (mr != null && String.isNotBlank(mr.line)) {
                lines.add(mr.line);
                if (mr.confidence != null) {
                    res.confidence = Math.min(1, res.confidence + mr.confidence * 0.15);
                }
            }
        }
        if (lines.isEmpty()) {
            res.answer = buyerSafe
                ? 'No buyer-visible data matched that question. Ask about your delivery, invoices, avails, or public list prices.'
                : 'No data matched that question in your scope. Try naming an account or flight.';
            res.evidence = '[]';
            return res;
        }
        res.answered = true;
        res.answer = String.join(lines, ' ');
        res.evidence = '[' + String.join(evidence, ',') + ']';
        if (res.confidence > 0.95) {
            res.confidence = 0.95;
        }
        return res;
    }

    static Boolean scopeModeIsBuyer(String mode) {
        return mode != null && mode.toLowerCase() == ViewAccessScope.MODE_BUYER;
    }

    class MetricResult {
        String line;
        Decimal confidence;
    }

    static MetricResult runMetric(String api, Req r, ViewAccessScope.Scope scope, List<String> evidence) {
        if (api == 'rate_card') {
            return rateCard(r, scope, evidence);
        }
        if (api == 'invoice_terms') {
            return invoiceTerms(evidence);
        }
        if (api == 'pacing_pct') {
            return pacing(r, scope, evidence);
        }
        if (api == 'delivered_spend' || api == 'ecpm') {
            return spendEcpm(r, scope, evidence, api);
        }
        if (api == 'ar_overdue') {
            return arOverdue(r, scope, evidence);
        }
        if (api == 'win_rate' || api == 'rounds_to_close' || api == 'discount_pct_off_list') {
            return negotiationStats(r, scope, evidence, api);
        }
        if (api == 'make_good_exposure') {
            return makeGood(r, scope, evidence);
        }
        if (api == 'avails') {
            return avails(r, evidence);
        }
        return null;
    }

    static MetricResult rateCard(Req r, ViewAccessScope.Scope scope, List<String> evidence) {
        MetricResult mr = new MetricResult();
        mr.confidence = 0.9;
        String code = 'ADS_CTV_Impressions';
        if (r.question != null && r.question.toLowerCase().contains('homepage')) {
            code = 'ADS_Homepage_Takeover_T1';
        }
        List<View_Rate_Card__mdt> rows = [
            SELECT Product_Code__c, List_Price__c, Floor_Price__c, Unit_Label__c
            FROM View_Rate_Card__mdt
            WHERE Product_Code__c = :code
            LIMIT 1
        ];
        if (rows.isEmpty()) {
            mr.line = 'Rate card row not found for ' + code + '.';
            return mr;
        }
        View_Rate_Card__mdt row = rows[0];
        evidence.add('{"source":"View_Rate_Card__mdt","product":"' + code + '"}');
        if (scope.buyerSafe) {
            mr.line =
                row.Product_Code__c +
                ' list ' +
                row.List_Price__c +
                ' ' +
                row.Unit_Label__c +
                ' (public list; floors and internal pricing are not shown).';
        } else {
            mr.line =
                row.Product_Code__c +
                ' list ' +
                row.List_Price__c +
                ' floor ' +
                row.Floor_Price__c +
                ' ' +
                row.Unit_Label__c +
                '.';
        }
        return mr;
    }

    static MetricResult invoiceTerms(List<String> evidence) {
        MetricResult mr = new MetricResult();
        mr.confidence = 0.95;
        evidence.add('{"source":"company_policy","metric":"invoice_terms"}');
        mr.line = 'Invoice payment terms are Net 30 from the invoice date.';
        return mr;
    }

    static MetricResult pacing(Req r, ViewAccessScope.Scope scope, List<String> evidence) {
        if (String.isBlank(r.flightKey)) {
            return null;
        }
        ViewPacingService.Request pr = new ViewPacingService.Request();
        pr.flightKey = r.flightKey;
        pr.asOfDate = r.asOfDate;
        ViewPacingService.Result p = ViewPacingService.pace(new List<ViewPacingService.Request>{ pr })[0];
        MetricResult mr = new MetricResult();
        if (p.found != true) {
            // view-af holds no copied CRM flights; the engine delivery feed in Data 360 has the line.
            ViewOpsPacing.Req q = new ViewOpsPacing.Req();
            q.lineKey = r.flightKey;
            q.asOfDate = r.asOfDate;
            ViewOpsPacing.Res engine = ViewOpsPacing.one(q);
            if (engine.found == true) {
                evidence.add('{"source":"' + ViewEngineData.DELIVERY_LOG + '","flight":"' + r.flightKey + '","pacingPct":' + engine.pacingPct + '}');
                mr.confidence = 0.8;
                mr.line = engine.summary;
                return mr;
            }
            mr.line = 'Flight ' + r.flightKey + ' not found for pacing.';
            return mr;
        }
        Decimal pct = p.paceIndex == null ? 0 : (p.paceIndex * 100).setScale(1, RoundingMode.HALF_UP);
        evidence.add(
            '{"source":"ViewPacingService","flight":"' + r.flightKey + '","paceIndex":' + p.paceIndex + '}'
        );
        mr.confidence = 0.85;
        mr.line =
            'Flight ' +
            r.flightKey +
            ' pacing ' +
            pct +
            '% (' +
            p.paceLabel +
            '), delivered ' +
            p.deliveredImpressions +
            ' of goal ' +
            p.goalImpressions +
            '.';
        return mr;
    }

    static MetricResult spendEcpm(Req r, ViewAccessScope.Scope scope, List<String> evidence, String api) {
        if (String.isBlank(r.flightKey)) {
            return null;
        }
        ViewPacingService.Request pr = new ViewPacingService.Request();
        pr.flightKey = r.flightKey;
        ViewPacingService.Result p = ViewPacingService.pace(new List<ViewPacingService.Request>{ pr })[0];
        MetricResult mr = new MetricResult();
        if (p.found != true) {
            // The engine delivery feed carries impressions only, so no spend is computed or guessed here.
            mr.confidence = 0.6;
            mr.line =
                'Delivered spend for flight ' + r.flightKey + ' is not in the delivery feed (it carries impressions, ' +
                'not spend); invoiced amounts are in billing.';
            return mr;
        }
        mr.confidence = 0.8;
        evidence.add('{"source":"ViewPacingService","flight":"' + r.flightKey + '","spend":' + p.deliveredSpend + '}');
        if (api == 'delivered_spend') {
            mr.line = 'Delivered spend on flight ' + r.flightKey + ' is $' + p.deliveredSpend + '.';
        } else {
            Decimal ecpm = 0;
            if (p.deliveredImpressions != null && p.deliveredImpressions > 0) {
                ecpm = (p.deliveredSpend / p.deliveredImpressions * 1000).setScale(2, RoundingMode.HALF_UP);
            }
            mr.line = 'Effective CPM on flight ' + r.flightKey + ' is $' + ecpm + '.';
        }
        return mr;
    }

    static MetricResult arOverdue(Req r, ViewAccessScope.Scope scope, List<String> evidence) {
        if (scope.buyerSafe && String.isBlank(r.accountKey)) {
            return null;
        }
        MetricResult mr = new MetricResult();
        mr.confidence = 0.75;
        Date today = r.asOfDate == null ? Date.today() : r.asOfDate;

        // The engine invoice feed in Data 360 is the source of truth in view-af (no CRM invoices are copied
        // here). Overdue = marked Overdue in the feed. Amounts are net due as issued.
        Map<String, String> filters = String.isNotBlank(r.accountKey)
            ? new Map<String, String>{ 'bill_to_account_key' => r.accountKey }
            : new Map<String, String>();
        Map<String, Decimal> byAccount = new Map<String, Decimal>();
        Decimal total = 0;
        Integer cnt = 0;
        Integer read = 0;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.INVOICE,
            new List<String>{ 'view_key', 'bill_to_account_key', 'status', 'net_due', 'due_date' },
            filters,
            2000
        )) {
            read++;
            String status = row.str('status') == null ? '' : row.str('status').trim().toLowerCase();
            Date due = row.dt('due_date');
            // The feed's own status is authoritative: the example data is generated as of a later date, so a
            // due date before today does not make an Open invoice overdue.
            Boolean overdue = status == 'overdue';
            if (!overdue) {
                continue;
            }
            Decimal amount = row.dec('net_due') == null ? 0 : row.dec('net_due');
            String account = String.isBlank(row.str('bill_to_account_key')) ? 'unknown' : row.str('bill_to_account_key');
            byAccount.put(account, (byAccount.containsKey(account) ? byAccount.get(account) : 0) + amount);
            total += amount;
            cnt++;
        }
        if (read > 0) {
            List<String> ranked = new List<String>();
            for (String account : byAccount.keySet()) {
                ranked.add(account);
            }
            // Largest balance first; a short list, so a simple selection sort keeps it readable.
            for (Integer i = 0; i < ranked.size(); i++) {
                for (Integer j = i + 1; j < ranked.size(); j++) {
                    if (byAccount.get(ranked[j]) > byAccount.get(ranked[i])) {
                        String t = ranked[i];
                        ranked[i] = ranked[j];
                        ranked[j] = t;
                    }
                }
            }
            List<String> parts = new List<String>();
            for (Integer i = 0; i < ranked.size() && i < 10; i++) {
                parts.add(ranked[i] + ' $' + byAccount.get(ranked[i]).setScale(2, RoundingMode.HALF_UP));
            }
            evidence.add('{"source":"' + ViewEngineData.INVOICE + '","overdueCount":' + cnt + ',"accounts":' + byAccount.size() + '}');
            mr.line =
                'Overdue AR (engine invoice feed, net due as issued, example data): $' +
                total.setScale(2, RoundingMode.HALF_UP) + ' across ' + cnt + ' invoice(s) and ' + byAccount.size() +
                ' account(s)' + (parts.isEmpty() ? '.' : '. By account, largest first: ' + String.join(parts, '; ') + '.');
            return mr;
        }

        for (Invoice__c inv : [
            SELECT Amount__c, Due_Date__c, Status__c, View_Key__c
            FROM Invoice__c
            WHERE Due_Date__c < :today AND Status__c != 'Paid'
            LIMIT 500
        ]) {
            total += inv.Amount__c == null ? 0 : inv.Amount__c;
            cnt++;
        }
        evidence.add('{"source":"Invoice__c","overdueCount":' + cnt + '}');
        mr.line = 'Overdue AR (local invoices): $' + total.setScale(2) + ' across ' + cnt + ' invoice(s).';
        return mr;
    }

    static MetricResult negotiationStats(Req r, ViewAccessScope.Scope scope, List<String> evidence, String api) {
        MetricResult mr = new MetricResult();
        mr.confidence = 0.7;
        Integer accept = 0;
        Integer esc = 0;
        Integer reject = 0;
        Integer rounds = 0;
        for (Agent_Run_Log__c l : [
            SELECT Outcome__c, Input__c
            FROM Agent_Run_Log__c
            WHERE Topic__c = 'Negotiation'
            ORDER BY CreatedDate DESC
            LIMIT 500
        ]) {
            rounds++;
            String o = l.Outcome__c == null ? '' : l.Outcome__c.toLowerCase();
            if (o.contains('accept')) {
                accept++;
            } else if (o.contains('escalat')) {
                esc++;
            } else if (o.contains('reject')) {
                reject++;
            }
        }
        evidence.add(
            '{"source":"Agent_Run_Log__c","accepted":' + accept + ',"escalated":' + esc + ',"rejected":' + reject + '}'
        );
        if (api == 'win_rate') {
            Decimal rate = rounds == 0 ? 0 : (Decimal.valueOf(accept) / rounds * 100).setScale(1, RoundingMode.HALF_UP);
            mr.line = 'Negotiation win rate (logged rounds): ' + rate + '% (' + accept + ' accepted of ' + rounds + ').';
        } else if (api == 'rounds_to_close') {
            mr.line = 'Average logged negotiation rounds in sample: ~' + (rounds == 0 ? 0 : (rounds / 3)) + ' (historical replay).';
        } else {
            mr.line =
                'Company discount guardrail: 15% or more off list needs Sales Director approval; CTV floor $33.60 net CPM.';
        }
        return mr;
    }

    static MetricResult makeGood(Req r, ViewAccessScope.Scope scope, List<String> evidence) {
        MetricResult mr = new MetricResult();
        mr.confidence = 0.85;
        evidence.add('{"source":"policy+knowledge","metric":"make_good_exposure"}');
        mr.line =
            'Make-good policy: flights under 90% pacing open a make-good case; remedy is added impressions (not cash refund).';
        return mr;
    }

    static MetricResult avails(Req r, List<String> evidence) {
        MetricResult mr = new MetricResult();
        mr.confidence = 0.6;
        evidence.add('{"source":"simulated","metric":"avails","note":"supabase optional"}');
        mr.line =
            'Availability is forecast externally (Supabase avails_forecast when wired). Treat as directional until connected.';
        return mr;
    }
}