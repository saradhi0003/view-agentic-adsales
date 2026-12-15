/**
 * Ad Ops and Creative QA specialist for the View Sales Assistant orchestrator.
 * Reads creative and view_brand_safety_rule through ViewEngineData: spec status, approval status and
 * the brand safety action for a category and tier. Read and explain only; it changes nothing and
 * computes no money.
 */
public with sharing class ViewOpsCreativeQA {
    static final Set<String> SPEC_OK = new Set<String>{ 'pass', 'passed', 'ok', 'valid', 'approved', 'in_spec' };
    static final Set<String> APPROVAL_OK = new Set<String>{ 'approved', 'accepted', 'live' };
    static final Set<String> APPROVAL_BLOCKED = new Set<String>{ 'rejected', 'blocked', 'failed' };

    public class Req {
        @InvocableVariable(required=true label='Flight or line key' description='View key of the line item the creative belongs to')
        public String flightKey;
        @InvocableVariable(label='Account name or key')
        public String accountKey;
        @InvocableVariable(label='Brand safety category' description='Category to check, e.g. News, Gambling')
        public String brandSafetyCategory;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String flightKey;
        @InvocableVariable public Integer creativeCount;
        @InvocableVariable public Integer specIssueCount;
        @InvocableVariable public String specIssues;
        @InvocableVariable public Integer approvalPendingCount;
        @InvocableVariable public Integer approvalBlockedCount;
        @InvocableVariable public String languages;
        @InvocableVariable public String lengths;
        @InvocableVariable public String brandSafetyCategory;
        @InvocableVariable public String brandSafetyAction;
        @InvocableVariable public String blockingRules;
        @InvocableVariable(description='Launch blocked, launch at risk or ready') public String readiness;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
    }

    @InvocableMethod(
        label='View Ops Creative QA'
        description='Ad ops and creative QA specialist: creative spec status, approval status and the brand safety action for a category. Read only.'
        category='View'
    )
    public static List<Res> check(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.found = false;
        res.creativeCount = 0;
        res.specIssueCount = 0;
        res.approvalPendingCount = 0;
        res.approvalBlockedCount = 0;
        res.flightKey = r == null ? null : r.flightKey;
        res.brandSafetyCategory = r == null ? null : r.brandSafetyCategory;
        res.sources = ViewEngineData.sourceNote(new List<String>{ ViewEngineData.CREATIVE, ViewEngineData.BRAND_SAFETY_RULE });
        if (r == null || String.isBlank(r.flightKey)) {
            res.readiness = 'unknown';
            res.summary = 'Name the flight or line key to check creative.';
            return res;
        }

        List<String> issues = new List<String>();
        Set<String> languages = new Set<String>();
        Set<String> lengths = new Set<String>();
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.CREATIVE,
            new List<String>{ 'view_key', 'flight_key', 'language', 'length_sec', 'spec_status', 'approval_status' },
            new Map<String, String>{ 'flight_key' => r.flightKey },
            200
        )) {
            res.creativeCount++;
            String key = row.str('view_key');
            String spec = lower(row.str('spec_status'));
            String approval = lower(row.str('approval_status'));
            if (String.isNotBlank(row.str('language'))) {
                languages.add(row.str('language'));
            }
            if (row.intg('length_sec') != null) {
                lengths.add(String.valueOf(row.intg('length_sec')) + 's');
            }
            if (String.isNotBlank(spec) && !SPEC_OK.contains(spec)) {
                res.specIssueCount++;
                if (issues.size() < 5) {
                    issues.add((key == null ? 'creative' : key) + ': spec ' + row.str('spec_status'));
                }
            }
            if (APPROVAL_BLOCKED.contains(approval)) {
                res.approvalBlockedCount++;
            } else if (String.isNotBlank(approval) && !APPROVAL_OK.contains(approval)) {
                res.approvalPendingCount++;
            }
        }
        res.found = res.creativeCount > 0;
        res.specIssues = issues.isEmpty() ? 'none' : String.join(issues, '; ');
        res.languages = languages.isEmpty() ? 'none recorded' : String.join(new List<String>(languages), ', ');
        res.lengths = lengths.isEmpty() ? 'none recorded' : String.join(new List<String>(lengths), ', ');

        readBrandSafety(r.brandSafetyCategory, res);
        res.readiness = readiness(res);
        res.summary = summary(res);
        return res;
    }

    static void readBrandSafety(String category, Res res) {
        List<String> blocking = new List<String>();
        Map<String, String> filters = String.isBlank(category) ? null : new Map<String, String>{ 'Category' => category };
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.BRAND_SAFETY_RULE,
            new List<String>{ 'RuleId', 'Category', 'Tier', 'Action' },
            filters,
            200
        )) {
            String action = row.str('Action');
            String ruleCategory = row.str('Category');
            if (String.isNotBlank(category) && res.brandSafetyAction == null) {
                res.brandSafetyAction = action + (row.intg('Tier') == null ? '' : ' (tier ' + row.intg('Tier') + ')');
            }
            if (String.isNotBlank(action) && lower(action).contains('block') && blocking.size() < 6) {
                blocking.add(ruleCategory + ' -> ' + action);
            }
        }
        res.blockingRules = blocking.isEmpty() ? 'none' : String.join(blocking, '; ');
    }

    static String readiness(Res res) {
        if (!res.found) {
            return 'unknown';
        }
        if (res.approvalBlockedCount > 0 || (res.brandSafetyAction != null && lower(res.brandSafetyAction).contains('block'))) {
            return 'launch blocked';
        }
        if (res.specIssueCount > 0 || res.approvalPendingCount > 0) {
            return 'launch at risk';
        }
        return 'ready';
    }

    static String summary(Res res) {
        if (!res.found) {
            return 'No creative rows for ' + res.flightKey + ' in the creative feed. Brand safety rules read: ' + res.blockingRules + '.';
        }
        String s =
            res.creativeCount +
            ' creative(s) on ' +
            res.flightKey +
            ': ' +
            res.specIssueCount +
            ' with a spec issue, ' +
            res.approvalPendingCount +
            ' awaiting approval, ' +
            res.approvalBlockedCount +
            ' rejected. Lengths ' +
            res.lengths +
            ', languages ' +
            res.languages +
            '. Status: ' +
            res.readiness +
            '.';
        if (res.specIssueCount > 0) {
            s += ' Spec issues: ' + res.specIssues + '.';
        }
        if (String.isNotBlank(res.brandSafetyCategory)) {
            s += ' Brand safety for ' + res.brandSafetyCategory + ': ' + (res.brandSafetyAction == null ? 'no rule found' : res.brandSafetyAction) + '.';
        }
        if (res.blockingRules != 'none') {
            s += ' Blocking rules: ' + res.blockingRules + '.';
        }
        return s;
    }

    static String lower(String v) {
        return v == null ? null : v.trim().toLowerCase();
    }
}
