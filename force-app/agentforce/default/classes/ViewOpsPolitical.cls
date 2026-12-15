/**
 * Political and Compliance specialist for the View Sales Assistant orchestrator.
 * Reads political_record through ViewEngineData: sponsor type, the political window, the disclosure
 * state and the recorded rate check.
 *
 * Money guardrail: the lowest-unit-rate comparison runs only on numbers the caller already got back
 * from price_lines (ViewPricingService). This action never looks up a rate card and never computes or
 * proposes a price.
 */
public with sharing class ViewOpsPolitical {
    static final Set<String> DISCLOSURE_DONE = new Set<String>{ 'filed', 'complete', 'completed', 'on file', 'yes', 'true' };

    public class Req {
        @InvocableVariable(required=true label='Insertion order or political record key')
        public String orderKey;
        @InvocableVariable(label='Account name or key')
        public String accountKey;
        @InvocableVariable(label='Priced net unit price' description='netUnitPrice from the price_lines output. Never a number you worked out yourself.')
        public Decimal pricedNetUnitPrice;
        @InvocableVariable(label='Lowest unit rate' description='The lowest comparable unit rate price_lines returned for this product. Never a number you worked out yourself.')
        public Decimal lowestUnitRate;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String orderKey;
        @InvocableVariable public String sponsorType;
        @InvocableVariable(description='Political window the order falls in') public String politicalWindow;
        @InvocableVariable public String disclosure;
        @InvocableVariable public Boolean disclosureOnFile;
        @InvocableVariable public String rateCheck;
        @InvocableVariable public String status;
        @InvocableVariable public Boolean lowestUnitRateChecked;
        @InvocableVariable public Boolean lowestUnitRateOk;
        @InvocableVariable public String lowestUnitRateNote;
        @InvocableVariable(description='clear, blocked or needs review') public String complianceState;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
        @InvocableVariable public String moneyNote;
    }

    @InvocableMethod(
        label='View Ops Political'
        description='Political and compliance specialist: sponsor type, political window, disclosure state, and a lowest-unit-rate comparison on price_lines output only. Never prices anything.'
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
        res.disclosureOnFile = false;
        res.lowestUnitRateChecked = false;
        res.orderKey = r == null ? null : r.orderKey;
        res.sources = ViewEngineData.sourceNote(new List<String>{ ViewEngineData.POLITICAL_RECORD });
        res.moneyNote =
            'No rate is looked up or computed here. The lowest-unit-rate comparison uses only the netUnitPrice ' +
            'and lowest comparable rate that price_lines returned.';
        if (r == null || String.isBlank(r.orderKey)) {
            res.complianceState = 'needs review';
            res.summary = 'Name the insertion order or political record key to check compliance.';
            return res;
        }

        List<ViewEngineData.Row> rows = ViewEngineData.fetch(
            ViewEngineData.POLITICAL_RECORD,
            new List<String>{ 'view_key', 'insertion_order_key', 'sponsor_type', 'window', 'disclosure', 'rate_check', 'status' },
            new Map<String, String>{ 'insertion_order_key' => r.orderKey },
            50
        );
        if (rows.isEmpty()) {
            rows = ViewEngineData.fetch(
                ViewEngineData.POLITICAL_RECORD,
                new List<String>{ 'view_key', 'insertion_order_key', 'sponsor_type', 'window', 'disclosure', 'rate_check', 'status' },
                new Map<String, String>{ 'view_key' => r.orderKey },
                50
            );
        }
        if (!rows.isEmpty()) {
            ViewEngineData.Row row = rows[0];
            res.found = true;
            res.sponsorType = row.str('sponsor_type');
            res.politicalWindow = row.str('window');
            res.disclosure = row.str('disclosure');
            res.rateCheck = row.str('rate_check');
            res.status = row.str('status');
            res.disclosureOnFile = res.disclosure != null && DISCLOSURE_DONE.contains(res.disclosure.trim().toLowerCase());
        }

        compareLowestUnitRate(r, res);
        res.complianceState = complianceState(res);
        res.summary = summary(res);
        return res;
    }

    static void compareLowestUnitRate(Req r, Res res) {
        if (r.pricedNetUnitPrice == null || r.lowestUnitRate == null) {
            res.lowestUnitRateNote =
                'Lowest unit rate not checked. Call price_lines first and pass its netUnitPrice plus the lowest ' +
                'comparable unit rate it returned; this action does not price.';
            return;
        }
        res.lowestUnitRateChecked = true;
        res.lowestUnitRateOk = r.pricedNetUnitPrice <= r.lowestUnitRate;
        res.lowestUnitRateNote = res.lowestUnitRateOk
            ? 'The priced net unit rate from price_lines is at or below the lowest comparable unit rate it returned, so the lowest-unit-rate rule is met.'
            : 'The priced net unit rate from price_lines is above the lowest comparable unit rate it returned. A political order has to be at or below it: re-run price_lines before confirming.';
    }

    static String complianceState(Res res) {
        if (!res.found) {
            return 'needs review';
        }
        if (res.lowestUnitRateChecked && res.lowestUnitRateOk == false) {
            return 'blocked';
        }
        if (!res.disclosureOnFile) {
            return 'blocked';
        }
        if (String.isNotBlank(res.status) && res.status.trim().toLowerCase().contains('hold')) {
            return 'blocked';
        }
        if (!res.lowestUnitRateChecked) {
            return 'needs review';
        }
        return 'clear';
    }

    static String summary(Res res) {
        if (!res.found) {
            return 'No political record for ' + res.orderKey + ' in the political feed. Treat the order as unverified until one exists. ' + res.lowestUnitRateNote;
        }
        return 'Political order ' +
            res.orderKey +
            ': sponsor ' +
            (res.sponsorType == null ? 'unrecorded' : res.sponsorType) +
            ', window ' +
            (res.politicalWindow == null ? 'unrecorded' : res.politicalWindow) +
            ', disclosure ' +
            (res.disclosure == null ? 'missing' : res.disclosure) +
            (res.disclosureOnFile ? ' (on file)' : ' (NOT on file: file it before the order runs)') +
            ', recorded rate check ' +
            (res.rateCheck == null ? 'none' : res.rateCheck) +
            ', status ' +
            (res.status == null ? 'unrecorded' : res.status) +
            '. Compliance: ' +
            res.complianceState +
            '. ' +
            res.lowestUnitRateNote;
    }
}
