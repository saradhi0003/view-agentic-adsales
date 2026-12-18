/**
 * Deterministic router for the one internal agent (View_Sales_Assistant).
 *
 * The agent script decides what to say; this action decides which specialists the question needs, so
 * the fan-out is the same every time and does not drift with the model. It returns every specialist
 * that matches (more than one is normal), the action to call for each, the inputs still missing, and
 * the Sources line to put under the combined answer.
 *
 * Employee only: a buyer-scope call is refused here. Buyers are served by View_Buyer_Desk.
 * Money rule: this action never prices. When a question touches money it says so and names the fixed
 * money actions (get_rate_card, price_lines) for the agent to call instead.
 */
public with sharing class ViewOrchestrator {
    public static final String ROUTE_VERSION = 'p2o-showcase-1';
    public static final String MONEY_ACTIONS = 'get_rate_card, price_lines';
    public static final String FALLBACK_SPECIALIST = 'Data & Policy';
    public static final String FALLBACK_ACTION = 'answer_with_data';

    static final Set<String> MONEY_WORDS = new Set<String>{
        'price', 'pricing', 'rate card', 'rate', 'cpm', 'quote', 'proposal', 'discount', 'total',
        'offer', 'floor', 'bundle', 'credit', 'refund', 'commission', 'payable'
    };

    /** One routing rule. Keywords and inputs live here, not in the prompt. */
    class Rule {
        String specialist;
        String action;
        List<String> keywords;
        List<String> inputs;
        Rule(String specialist, String action, List<String> keywords, List<String> inputs) {
            this.specialist = specialist;
            this.action = action;
            this.keywords = keywords;
            this.inputs = inputs;
        }
    }

    static List<Rule> rules() {
        List<Rule> rules = new List<Rule>();
        rules.add(
            new Rule(
                'Delivery & Pacing',
                'view_ops_pacing',
                new List<String>{
                    'pacing', 'pace', 'delivery', 'delivering', 'deliver', 'under-deliver', 'underdeliver',
                    'shortfall', 'make-good', 'makegood', 'make good', 'behind', 'flight', 'ctv', 'display',
                    'inventory'
                },
                // lineKey optional: ViewOpsPacing defaults to active CTV & Display scope.
                new List<String>()
            )
        );
        rules.add(
            new Rule(
                'Ad Ops & Creative QA',
                'view_ops_creative_qa',
                new List<String>{
                    'creative', 'asset', 'spec', 'tag', 'traffick', 'brand safety', 'aspect ratio',
                    'approval', 'qa', 'bitrate'
                },
                new List<String>{ 'lineKey' }
            )
        );
        rules.add(
            new Rule(
                'Political & Compliance',
                'view_ops_political',
                new List<String>{
                    'political', 'candidate', 'election', 'disclosure', 'lowest unit rate', 'lur',
                    'issue ad', 'compliance', 'sponsor'
                },
                new List<String>{ 'orderKey' }
            )
        );
        rules.add(
            new Rule(
                'Audience & Privacy',
                'view_ops_audience',
                new List<String>{
                    'segment', 'audience', 'consent', 'privacy', 'ccpa', 'coppa', 'gdpr', 'targeting',
                    'first-party', 'first party', 'opt-in'
                },
                new List<String>{ 'segmentId' }
            )
        );
        rules.add(
            new Rule(
                'Partner Share',
                'view_ops_partner',
                new List<String>{ 'partner', 'rev share', 'revshare', 'revenue share', 'settlement', 'payable' },
                new List<String>{ 'partnerKey' }
            )
        );
        rules.add(
            new Rule(
                'Billing & Reconciliation',
                'view_ops_billing',
                new List<String>{
                    'invoice', 'billing', 'bill', 'payment', 'paid', 'overdue', 'past due', 'credit memo',
                    'collections', 'days late', 'reconcil', 'dso'
                },
                new List<String>{ 'invoiceKey or accountKey' }
            )
        );
        rules.add(
            new Rule(
                'RevOps Forecast',
                'view_ops_forecast',
                new List<String>{
                    'forecast', 'quota', 'commit', 'attainment', 'pipeline', 'best case', 'territory',
                    'revops', 'margin', 'q2'
                },
                // repKey optional: ViewOpsForecast defaults to team / Q2 scope.
                new List<String>()
            )
        );
        rules.add(
            new Rule(
                'Executive Brief',
                'view_ops_brief',
                new List<String>{ 'brief', 'executive', 'exec', 'qbr', 'top movers', 'what should i know', 'status' },
                new List<String>{ 'accountKey' }
            )
        );
        rules.add(
            new Rule(
                'Deal Desk & Proposal',
                MONEY_ACTIONS,
                new List<String>{
                    'price', 'pricing', 'rate card', 'cpm', 'quote', 'proposal', 'discount', 'offer', 'floor', 'bundle'
                },
                new List<String>{ 'productCode', 'quantity' }
            )
        );
        rules.add(
            new Rule(
                'Account Growth',
                'answer_with_data, get_seller_context',
                new List<String>{ 'growth', 'upsell', 'whitespace', 'renewal', 'expand', 'win rate', 'relationship' },
                new List<String>{ 'accountKey' }
            )
        );
        rules.add(
            new Rule(
                'Yield & Inventory',
                'answer_with_data',
                new List<String>{ 'avails', 'availability', 'inventory', 'yield', 'sell-through', 'sell through', 'fill rate' },
                new List<String>{ 'productCode' }
            )
        );
        return rules;
    }

    public class Req {
        @InvocableVariable(required=true label='Employee question' description='The question verbatim.')
        public String question;
        @InvocableVariable(label='Scope: seller, csm or manager' description='Buyer scope is refused; buyers use View Buyer Desk.')
        public String scopeMode;
        @InvocableVariable(label='Account name or key') public String accountKey;
        @InvocableVariable(label='Line or flight key') public String lineKey;
        @InvocableVariable(label='Insertion order key') public String orderKey;
        @InvocableVariable(label='Segment id') public String segmentId;
        @InvocableVariable(label='Partner key') public String partnerKey;
        @InvocableVariable(label='Rep key') public String repKey;
        @InvocableVariable(label='Invoice key') public String invoiceKey;
    }

    public class Res {
        @InvocableVariable public Boolean routed;
        @InvocableVariable public Boolean employeeOnly;
        @InvocableVariable(description='Specialists to call, comma separated. More than one is normal.') public String specialists;
        @InvocableVariable(description='Actions to call, in order') public String actions;
        @InvocableVariable(description='Inputs still needed before those actions can run') public String missingInputs;
        @InvocableVariable public Boolean needsMoneyActions;
        @InvocableVariable(description='The only actions allowed to produce a price or total') public String moneyActions;
        @InvocableVariable(description='Numbered call plan for this turn') public String plan;
        @InvocableVariable(description='Ready-made Sources line for the combined answer') public String sourcesLine;
        @InvocableVariable public String rationale;
        @InvocableVariable public String scopeApplied;
        @InvocableVariable public String routeVersion;
    }

    @InvocableMethod(
        label='View Orchestrator Route'
        description='Deterministic map from an employee question to every specialist it needs, the actions to call, and the inputs still missing. Employee only; never prices.'
        category='View'
    )
    public static List<Res> route(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.routed = false;
        res.employeeOnly = true;
        res.needsMoneyActions = false;
        res.moneyActions = MONEY_ACTIONS;
        res.routeVersion = ROUTE_VERSION;
        String question = r == null || r.question == null ? '' : r.question.toLowerCase();

        ViewAccessScope.Scope scope = ViewAccessScope.resolve(r == null ? null : r.scopeMode, null);
        res.scopeApplied = scope.filterDescription;
        if (scope.buyerSafe) {
            res.plan = 'Stop. Do not answer.';
            res.specialists = 'none';
            res.actions = 'none';
            res.sourcesLine = 'Sources: none';
            res.rationale =
                'The View Sales Assistant is the internal front door for View employees. A buyer question belongs to ' +
                'the View Buyer Desk agent, which escalates to the account seller or CSM in Slack when it needs a person.';
            return res;
        }
        if (String.isBlank(question)) {
            res.plan = 'Ask the employee what they need.';
            res.specialists = 'none';
            res.actions = 'none';
            res.sourcesLine = 'Sources: none';
            res.rationale = 'No question to route.';
            return res;
        }

        List<String> specialists = new List<String>();
        List<String> actions = new List<String>();
        List<String> missing = new List<String>();
        for (Rule rule : rules()) {
            if (!matches(question, rule.keywords)) {
                continue;
            }
            specialists.add(rule.specialist);
            actions.add(rule.action);
            for (String input : rule.inputs) {
                if (!supplied(r, input)) {
                    missing.add(rule.specialist + ' needs ' + input);
                }
            }
        }
        if (specialists.isEmpty()) {
            specialists.add(FALLBACK_SPECIALIST);
            actions.add(FALLBACK_ACTION);
            res.rationale =
                'No specialist keyword matched, so answer from the semantic layer with ' +
                FALLBACK_ACTION +
                ' and say what extra detail would let a specialist help.';
        } else {
            res.rationale =
                'Matched ' +
                specialists.size() +
                ' specialist(s) on the question. Call every one of them, then give one combined answer: do not make the ' +
                'employee ask again per domain.';
        }

        res.routed = true;
        res.specialists = String.join(specialists, ', ');
        res.actions = String.join(actions, ', ');
        res.missingInputs = missing.isEmpty() ? 'none' : String.join(missing, '; ');
        res.needsMoneyActions = matches(question, new List<String>(MONEY_WORDS));
        res.sourcesLine = 'Sources: ' + res.specialists;
        res.plan = plan(specialists, actions, res.needsMoneyActions, missing);
        return res;
    }

    static Boolean matches(String question, List<String> keywords) {
        for (String k : keywords) {
            if (question.contains(k)) {
                return true;
            }
        }
        return false;
    }

    static Boolean supplied(Req r, String input) {
        if (r == null) {
            return false;
        }
        if (input == 'lineKey') {
            return String.isNotBlank(r.lineKey);
        }
        if (input == 'orderKey') {
            return String.isNotBlank(r.orderKey);
        }
        if (input == 'segmentId') {
            return String.isNotBlank(r.segmentId);
        }
        if (input == 'partnerKey') {
            return String.isNotBlank(r.partnerKey);
        }
        if (input == 'repKey') {
            return String.isNotBlank(r.repKey);
        }
        if (input == 'accountKey') {
            return String.isNotBlank(r.accountKey);
        }
        if (input == 'invoiceKey or accountKey') {
            return String.isNotBlank(r.invoiceKey) || String.isNotBlank(r.accountKey);
        }
        // productCode and quantity come from the employee in the turn, not from a key lookup.
        return false;
    }

    static String plan(List<String> specialists, List<String> actions, Boolean money, List<String> missing) {
        List<String> steps = new List<String>();
        for (Integer i = 0; i < specialists.size(); i++) {
            steps.add(String.valueOf(i + 1) + ') ' + specialists[i] + ': call ' + actions[i]);
        }
        String plan = String.join(steps, '. ') + '.';
        if (money) {
            plan +=
                ' Money in this question: every price, floor, total or counter must come from ' +
                MONEY_ACTIONS +
                ', stated exactly as returned. No specialist action may produce a price.';
        }
        if (!missing.isEmpty()) {
            plan += ' Missing inputs: ' + String.join(missing, '; ') + '. Ask once for them, or run the specialists you can.';
        }
        return plan + ' Then return ONE answer and end it with the Sources line.';
    }
}
