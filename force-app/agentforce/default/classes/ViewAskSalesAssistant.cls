/**
 * "Ask View Sales Assistant": the business-user tool on the Salesforce-hosted MCP server "viewseller".
 *
 * One question in, one answer out. ViewOrchestrator decides which specialists the question needs (the
 * same deterministic route View_Sales_Assistant uses), this class runs every read-only specialist it can
 * with the keys it has, and joins their summaries into ONE answer with the specialists used.
 *
 * Why a separate class: Apex allows one @InvocableMethod per class, and ViewOrchestrator's slot is taken
 * by route(), which View_Sales_Assistant calls as route_request. A hosted MCP tool also needs a global
 * invocable, so this thin global wrapper sits beside the orchestrator and reuses it.
 *
 * Runs with sharing as the calling user. Employee scope only (seller). Never prices: a money question is
 * answered with a pointer to get_rate_card / price_lines in View_Sales_Assistant, never with a number.
 */
global with sharing class ViewAskSalesAssistant {
    static final Pattern ACCOUNT_KEY = Pattern.compile('\\b(A\\d{3})\\b');
    static final Pattern LINE_KEY = Pattern.compile('\\b(FL\\d{4})\\b');
    static final Pattern ORDER_KEY = Pattern.compile('\\b(IO\\d{3})\\b');
    static final Pattern INVOICE_KEY = Pattern.compile('\\b(INV\\d{4})\\b');
    static final Pattern SEGMENT_KEY = Pattern.compile('\\b(SEG\\d{3})\\b');
    static final Pattern REP_KEY = Pattern.compile('\\b(U\\d{3})\\b');

    global class Req {
        @InvocableVariable(
            required=true
            label='Question'
            description='The employee question in plain language, e.g. "How is Crestline\'s CTV flight pacing and is its last invoice paid?". Include any keys you know (FL0110, INV0197, IO089).'
        )
        global String question;
        @InvocableVariable(
            label='Account name'
            description='Optional. Account name (e.g. Crestline Bank) or View account key (e.g. A013).'
        )
        global String accountName;
    }

    global class Res {
        @InvocableVariable(description='One combined answer from every specialist the question needed.')
        global String answer;
        @InvocableVariable(description='Specialists that were called, comma separated.')
        global String specialistsUsed;
        @InvocableVariable(description='Keys still needed for a fuller answer, or none.')
        global String missingInputs;
        @InvocableVariable(description='Sources line for the answer.')
        global String sources;
        @InvocableVariable(description='True when the question touches money: prices come only from get_rate_card / price_lines.')
        global Boolean needsMoneyActions;
    }

    @InvocableMethod(
        label='Ask View Sales Assistant'
        description='Ask View\'s internal sales desk one question (pacing, billing, ad ops, political, audience, partner, forecast, brief). Routes to every specialist the question needs and returns one answer plus the specialists used. Read only; never prices.'
        category='View'
    )
    global static List<Res> ask(List<Req> reqs) {
        List<Res> out = new List<Res>();
        if (reqs == null) {
            return out;
        }
        Map<String, String> keysByName = accountKeysByName(reqs);
        for (Req r : reqs) {
            out.add(one(r, keysByName));
        }
        return out;
    }

    /** One read of the CRM account stream for every account name in the batch. */
    static Map<String, String> accountKeysByName(List<Req> reqs) {
        Set<String> names = new Set<String>();
        for (Req r : reqs) {
            if (r != null && String.isNotBlank(r.accountName) && find(ACCOUNT_KEY, r.accountName) == null) {
                names.add(r.accountName.trim());
            }
        }
        Map<String, String> out = new Map<String, String>();
        if (names.isEmpty()) {
            return out;
        }
        for (ViewEngineData.Row row : ViewEngineData.fetchIn(
            ViewEngineData.ACCOUNT_STREAM,
            new List<String>{ 'Name', 'View_Key' },
            'Name',
            names,
            200
        )) {
            String name = row.str('Name');
            String key = row.str('View_Key');
            if (String.isNotBlank(name) && String.isNotBlank(key)) {
                out.put(name.trim().toLowerCase(), key);
            }
        }
        return out;
    }

    static Res one(Req r, Map<String, String> keysByName) {
        Res res = new Res();
        res.needsMoneyActions = false;
        if (r == null || String.isBlank(r.question)) {
            res.answer = 'Ask a question, for example: How is Crestline\'s CTV flight pacing and is its last invoice paid?';
            res.specialistsUsed = 'none';
            res.missingInputs = 'question';
            res.sources = 'Sources: none';
            return res;
        }
        String text = r.question + ' ' + (r.accountName == null ? '' : r.accountName);

        ViewOrchestrator.Req route = new ViewOrchestrator.Req();
        route.question = r.question;
        route.scopeMode = 'seller';
        route.accountKey = find(ACCOUNT_KEY, text);
        if (route.accountKey == null && String.isNotBlank(r.accountName)) {
            route.accountKey = keysByName.get(r.accountName.trim().toLowerCase());
        }
        route.lineKey = find(LINE_KEY, text);
        route.orderKey = find(ORDER_KEY, text);
        route.invoiceKey = find(INVOICE_KEY, text);
        route.segmentId = find(SEGMENT_KEY, text);
        route.repKey = find(REP_KEY, text);
        ViewOrchestrator.Res plan = ViewOrchestrator.one(route);
        res.needsMoneyActions = plan.needsMoneyActions == true;

        List<String> used = new List<String>();
        List<String> parts = new List<String>();
        String account = String.isNotBlank(r.accountName) ? r.accountName.trim() : route.accountKey;
        Set<String> wanted = new Set<String>((plan.specialists == null ? '' : plan.specialists).split(',\\s*'));

        if (wanted.contains('Delivery & Pacing')) {
            ViewOpsPacing.Req q = new ViewOpsPacing.Req();
            q.lineKey = route.lineKey;
            q.accountKey = route.accountKey;
            add(used, parts, 'Delivery & Pacing', ViewOpsPacing.one(q).summary);
        }
        if (wanted.contains('Ad Ops & Creative QA')) {
            ViewOpsCreativeQA.Req q = new ViewOpsCreativeQA.Req();
            q.flightKey = route.lineKey;
            q.accountKey = route.accountKey;
            add(used, parts, 'Ad Ops & Creative QA', ViewOpsCreativeQA.one(q).summary);
        }
        if (wanted.contains('Political & Compliance')) {
            ViewOpsPolitical.Req q = new ViewOpsPolitical.Req();
            q.orderKey = route.orderKey;
            q.accountKey = route.accountKey;
            add(used, parts, 'Political & Compliance', ViewOpsPolitical.one(q).summary);
        }
        if (wanted.contains('Audience & Privacy')) {
            ViewOpsAudience.Req q = new ViewOpsAudience.Req();
            q.segmentId = route.segmentId;
            add(used, parts, 'Audience & Privacy', ViewOpsAudience.one(q).summary);
        }
        if (wanted.contains('Partner Share')) {
            ViewOpsPartner.Req q = new ViewOpsPartner.Req();
            q.partnerKey = route.accountKey;
            add(used, parts, 'Partner Share', ViewOpsPartner.one(q).summary);
        }
        if (wanted.contains('Billing & Reconciliation')) {
            ViewOpsBilling.Req q = new ViewOpsBilling.Req();
            q.invoiceKey = route.invoiceKey;
            q.accountKey = route.accountKey;
            add(used, parts, 'Billing & Reconciliation', ViewOpsBilling.one(q).summary);
        }
        if (wanted.contains('RevOps Forecast')) {
            ViewOpsForecast.Req q = new ViewOpsForecast.Req();
            q.repKey = route.repKey;
            add(used, parts, 'RevOps Forecast', ViewOpsForecast.one(q).summary);
        }
        if (wanted.contains('Executive Brief')) {
            ViewOpsBrief.Req q = new ViewOpsBrief.Req();
            q.accountKey = route.accountKey;
            q.lineKey = route.lineKey;
            q.orderKey = route.orderKey;
            q.segmentId = route.segmentId;
            q.repKey = route.repKey;
            q.invoiceKey = route.invoiceKey;
            add(used, parts, 'Executive Brief', ViewOpsBrief.one(q).summary);
        }
        if (res.needsMoneyActions) {
            used.add('Deal Desk & Proposal');
            parts.add(
                'Deal Desk & Proposal: prices, floors and totals come only from get_rate_card and price_lines. ' +
                'Ask View Sales Assistant in Slack for the priced line; this tool never states a price.'
            );
        }
        if (used.isEmpty()) {
            used.add(ViewOrchestrator.FALLBACK_SPECIALIST);
            parts.add(
                'No specialist matched this question. Ask about pacing, billing, creative, political, audience, ' +
                'partner share, forecast or an exec brief, or ask View Sales Assistant in Slack.'
            );
        }

        String lead = String.isNotBlank(account) ? account + ': ' : '';
        res.answer = lead + String.join(parts, ' ');
        res.missingInputs = String.isBlank(plan.missingInputs) ? 'none' : plan.missingInputs;
        if (res.missingInputs != 'none') {
            res.answer += ' To go further, give: ' + res.missingInputs + '.';
        }
        res.specialistsUsed = String.join(used, ', ');
        res.sources = 'Sources: ' + res.specialistsUsed;
        return res;
    }

    static void add(List<String> used, List<String> parts, String specialist, String summary) {
        used.add(specialist);
        parts.add(specialist + ': ' + (String.isBlank(summary) ? 'nothing found.' : summary));
    }

    static String find(Pattern p, String text) {
        if (String.isBlank(text)) {
            return null;
        }
        Matcher m = p.matcher(text.toUpperCase());
        return m.find() ? m.group(1) : null;
    }
}
