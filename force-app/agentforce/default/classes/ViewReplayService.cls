/**
 * Nightly shadow replay (specs/replay-learn.md, step 2). Deterministic: no LLM, no callouts.
 * Takes the last N logged decisions in Agent_Run_Log__c, re-decides each one with the current
 * playbook rules, scores the replayed decision against the real outcome, and upserts one
 * shadow row per situation and night (Shadow__c = true, Backend__c = flow).
 *
 * P0 skeleton: quote/counter/outcome rounds (CPM offers vs floor and walk-away) and pacing
 * alerts are scored. Other decision types are logged as "unscored". No money math here:
 * prices come from the rate card (View_Rate_Card__mdt) and the playbook; nothing is priced.
 * Called by the scheduled flow View_Nightly_Replay.
 */
public with sharing class ViewReplayService {
    public static final Decimal DEFAULT_FLOOR_CPM = 33.60;   // CTV Standard floor, same as the replay suite
    public static final Decimal DEFAULT_MAX_DISCOUNT_PCT = 15;
    public static final Decimal PACING_ALERT_PCT = 90;
    private static final Set<String> NEGOTIATION_TYPES = new Set<String>{ 'quote', 'counter', 'outcome' };

    public class Request {
        @InvocableVariable(label='Max rows to replay')
        public Integer maxRows;
        @InvocableVariable(label='Playbook version label')
        public String playbookVersion;
    }

    public class Result {
        @InvocableVariable(label='Evaluated')
        public Integer evaluated = 0;
        @InvocableVariable(label='Matched')
        public Integer matched = 0;
        @InvocableVariable(label='Missed')
        public Integer missed = 0;
        @InvocableVariable(label='Unscored')
        public Integer unscored = 0;
    }

    /** Rules in force for the replay. Seller playbooks can only be stricter than these. */
    public class Rules {
        public Decimal floorCpm = DEFAULT_FLOOR_CPM;
        public Decimal walkAwayCpm = DEFAULT_FLOOR_CPM;
        public Decimal maxDiscountPct = DEFAULT_MAX_DISCOUNT_PCT;
        public Decimal pacingAlertPct = PACING_ALERT_PCT;
        public String version = 'v1';
    }

    @InvocableMethod(label='View Nightly Replay' description='Shadow-replays recent agent decisions with the current playbook rules. No LLM.')
    public static List<Result> runNightly(List<Request> requests) {
        Request req = (requests == null || requests.isEmpty() || requests[0] == null) ? new Request() : requests[0];
        Integer maxRows = (req.maxRows == null || req.maxRows <= 0) ? 200 : Math.min(req.maxRows, 2000);
        Rules rules = loadRules(String.isBlank(req.playbookVersion) ? 'v1' : req.playbookVersion);
        return new List<Result>{ replay(maxRows, rules) };
    }

    public static Result replay(Integer maxRows, Rules rules) {
        Result res = new Result();
        List<Agent_Run_Log__c> shadows = new List<Agent_Run_Log__c>();
        String night = Datetime.now().formatGmt('yyyyMMdd');
        for (Agent_Run_Log__c l : [
            SELECT Id, View_Key__c, Agent__c, Topic__c, Decision_Type__c, Input__c, Outcome__c, Outcome_Value__c
            FROM Agent_Run_Log__c
            WHERE Shadow__c = false
            ORDER BY CreatedDate DESC
            LIMIT :maxRows
        ]) {
            String type = classify(l.Decision_Type__c, l.Topic__c);
            Decimal value = firstNumber(l.Input__c);
            String action = decide(type, value, rules);
            String verdict = score(type, action, l.Outcome__c);
            res.evaluated++;
            if (verdict == 'match') res.matched++;
            else if (verdict == 'miss') res.missed++;
            else res.unscored++;
            shadows.add(new Agent_Run_Log__c(
                View_Key__c = ('SHADOW-' + l.View_Key__c + '-' + night).left(80),
                Agent__c = l.Agent__c,
                Topic__c = l.Topic__c,
                Decision_Type__c = type,
                Playbook_Version__c = rules.version,
                Backend__c = 'flow',
                Shadow__c = true,
                Model__c = 'none (deterministic replay)',
                Run_Timestamp__c = Datetime.now(),
                Input__c = 'Replay of ' + l.View_Key__c + (value == null ? '' : ' value ' + String.valueOf(value)),
                Outcome__c = 'shadow: ' + action + '; real: ' + (l.Outcome__c == null ? '' : l.Outcome__c.left(200)) + '; ' + verdict
            ));
        }
        if (!shadows.isEmpty()) {
            Database.upsert(shadows, Agent_Run_Log__c.View_Key__c, true);
        }
        return res;
    }

    /** Map a logged decision onto a replay family. Falls back to the topic for older rows without Decision_Type__c. */
    public static String classify(String decisionType, String topic) {
        String d = decisionType == null ? '' : decisionType.trim().toLowerCase();
        if (NEGOTIATION_TYPES.contains(d) || d == 'pacing' || d == 'makegood') return d;
        String t = topic == null ? '' : topic.toLowerCase();
        if (t.contains('negotiat') || t.contains('deal desk') || t.contains('proposal')) return 'counter';
        if (t.contains('pacing') || t.contains('delivery')) return 'pacing';
        return String.isBlank(d) ? 'other' : d;
    }

    /** Deterministic replay decision for one situation. */
    public static String decide(String type, Decimal value, Rules rules) {
        if (NEGOTIATION_TYPES.contains(type)) {
            if (value == null) return 'no offer';
            Decimal walkAway = rules.walkAwayCpm == null ? rules.floorCpm : Math.max(rules.walkAwayCpm, rules.floorCpm);
            if (value >= walkAway) return 'accept';
            if (value >= rules.floorCpm) return 'counter';
            return 'reject';
        }
        if (type == 'pacing') {
            if (value == null) return 'no reading';
            return value < rules.pacingAlertPct ? 'alert' : 'no alert';
        }
        return 'not replayed';
    }

    /** Compare the replayed action with what really happened. */
    public static String score(String type, String action, String realOutcome) {
        String o = realOutcome == null ? '' : realOutcome.toLowerCase();
        if (NEGOTIATION_TYPES.contains(type)) {
            if (action == 'no offer' || String.isBlank(o)) return 'unscored';
            Boolean realAccept = o.contains('accept');
            Boolean realReject = o.contains('reject') || o.contains('below floor');
            Boolean realCounter = o.contains('counter') || o.contains('escalat');
            if (action == 'accept') return realAccept ? 'match' : 'miss';
            if (action == 'reject') return realReject ? 'match' : 'miss';
            if (action == 'counter') return (realCounter || realReject) ? 'match' : 'miss';
        }
        if (type == 'pacing') {
            if (action == 'no reading' || String.isBlank(o)) return 'unscored';
            Boolean realAlert = o.contains('alert') || o.contains('makegood') || o.contains('make-good') || o.contains('under');
            return (action == 'alert') == realAlert ? 'match' : 'miss';
        }
        return 'unscored';
    }

    /**
     * Price-like number in a text: the first number with a decimal point (33.60, 59.9%), else the first
     * plain number. Quantities written as 2M, 500K or 2,000,000 are skipped.
     */
    public static Decimal firstNumber(String text) {
        if (String.isBlank(text)) return null;
        Matcher m = Pattern.compile('\\d+(?:\\.\\d+)?').matcher(text);
        String plain = null;
        while (m.find()) {
            String token = m.group();
            Integer endIdx = m.end();
            Integer startIdx = m.start();
            String next = endIdx < text.length() ? text.substring(endIdx, endIdx + 1) : '';
            String prev = startIdx > 0 ? text.substring(startIdx - 1, startIdx) : '';
            if (next == 'M' || next == 'K' || next == 'm' || next == 'k' || next == ',' || prev == ',') continue;
            if (token.contains('.')) return Decimal.valueOf(token);
            if (plain == null) plain = token;
        }
        return plain == null ? null : Decimal.valueOf(plain);
    }

    /** Company rules from the rate card, made stricter by the active seller playbook template if Data 360 has it. */
    public static Rules loadRules(String version) {
        Rules r = new Rules();
        r.version = version;
        try {
            for (View_Rate_Card__mdt rc : [
                SELECT Floor_Price__c FROM View_Rate_Card__mdt WHERE Product_Code__c = 'ADS_CTV_Impressions' LIMIT 1
            ]) {
                if (rc.Floor_Price__c != null) r.floorCpm = rc.Floor_Price__c;
            }
        } catch (Exception e) {
            // Keep the default floor if the rate card is not readable.
        }
        r.walkAwayCpm = r.floorCpm;
        try {
            List<SObject> pbs = Database.query(
                'SELECT Walk_Away_CPM_c__c, Max_Discount_Pct_c__c FROM Seller_Playbook_c_ViewRC__dll ' +
                'WHERE Is_Template_c__c = \'true\' AND Active_c__c = \'true\' LIMIT 50'
            );
            for (SObject pb : pbs) {
                Decimal walk = toDecimal(pb.get('Walk_Away_CPM_c__c'));
                Decimal maxD = toDecimal(pb.get('Max_Discount_Pct_c__c'));
                // Stricter only: never lower the walk-away below the floor, never raise the max discount.
                if (walk != null && walk > r.walkAwayCpm) r.walkAwayCpm = walk;
                if (maxD != null && maxD < r.maxDiscountPct) r.maxDiscountPct = maxD;
            }
        } catch (Exception e) {
            // Data 360 stream not available (tests, or before the SM-15 mapping): company rules only.
        }
        return r;
    }

    private static Decimal toDecimal(Object v) {
        if (v == null) return null;
        try { return Decimal.valueOf(String.valueOf(v)); } catch (Exception e) { return null; }
    }
}
