/**
 * Audience and Privacy specialist for the View Sales Assistant orchestrator.
 * Reads view_segment, view_segment_size and view_consent_rule through ViewEngineData: the segment
 * definition, its latest size, its consent basis, and whether a consent rule allows the use.
 * First-party definitions only; no person-level data and no money.
 */
public with sharing class ViewOpsAudience {
    public static final Integer MIN_TARGETABLE_SIZE = 1000;
    static final Set<String> ALLOWED_VALUES = new Set<String>{ 'true', 'yes', 'allowed', 'allow', 'y', '1' };

    public class Req {
        @InvocableVariable(required=true label='Segment id' description='Segment id from the audience feed, e.g. SEG012')
        public String segmentId;
        @InvocableVariable(label='As-of date' description='Latest size on or before this date. Defaults to today.')
        public Date asOfDate;
        @InvocableVariable(label='Privacy regime' description='e.g. CCPA, COPPA')
        public String regime;
        @InvocableVariable(label='Consent category' description='e.g. Health, Political, Children')
        public String category;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String segmentId;
        @InvocableVariable public String definition;
        @InvocableVariable public String consentBasis;
        @InvocableVariable public Integer latestSize;
        @InvocableVariable public Date sizeAsOf;
        @InvocableVariable public String regime;
        @InvocableVariable public String category;
        @InvocableVariable public Boolean consentAllowed;
        @InvocableVariable public Boolean consentChecked;
        @InvocableVariable public String consentNote;
        @InvocableVariable public Boolean targetable;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
    }

    @InvocableMethod(
        label='View Ops Audience'
        description='Audience and privacy specialist: segment definition, latest segment size and the consent rule that applies. Read only, first-party definitions only.'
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
        res.targetable = false;
        res.consentChecked = false;
        res.segmentId = r == null ? null : r.segmentId;
        res.regime = r == null ? null : r.regime;
        res.category = r == null ? null : r.category;
        res.sources = ViewEngineData.sourceNote(
            new List<String>{ ViewEngineData.SEGMENT, ViewEngineData.SEGMENT_SIZE, ViewEngineData.CONSENT_RULE }
        );
        if (r == null || String.isBlank(r.segmentId)) {
            res.summary = 'Name the segment id to check its size and consent basis.';
            return res;
        }
        Date asOf = r.asOfDate == null ? Date.today() : r.asOfDate;

        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.SEGMENT,
            new List<String>{ 'SegmentId', 'Definition', 'ConsentBasis' },
            new Map<String, String>{ 'SegmentId' => r.segmentId },
            10
        )) {
            res.found = true;
            res.definition = row.str('Definition');
            res.consentBasis = row.str('ConsentBasis');
        }

        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.SEGMENT_SIZE,
            new List<String>{ 'SegmentId', 'Date', 'Size' },
            new Map<String, String>{ 'SegmentId' => r.segmentId },
            500
        )) {
            Date day = row.dt('Date');
            if (day != null && day > asOf) {
                continue;
            }
            if (res.sizeAsOf != null && day != null && day < res.sizeAsOf) {
                continue;
            }
            res.sizeAsOf = day;
            res.latestSize = row.intg('Size');
        }

        checkConsent(r, res);
        res.targetable = res.found && res.latestSize != null && res.latestSize >= MIN_TARGETABLE_SIZE && res.consentAllowed != false;
        res.summary = summary(res, asOf);
        return res;
    }

    static void checkConsent(Req r, Res res) {
        if (String.isBlank(r.regime) && String.isBlank(r.category)) {
            res.consentNote =
                'No consent rule checked: name the privacy regime (for example CCPA) or the category to check. ' +
                'The segment consent basis above still applies.';
            return;
        }
        Map<String, String> filters = new Map<String, String>();
        if (String.isNotBlank(r.regime)) {
            filters.put('Regime', r.regime);
        }
        if (String.isNotBlank(r.category)) {
            filters.put('Category', r.category);
        }
        List<String> hits = new List<String>();
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.CONSENT_RULE,
            new List<String>{ 'RuleId', 'Regime', 'Category', 'Allowed' },
            filters,
            50
        )) {
            res.consentChecked = true;
            Boolean allowed = ALLOWED_VALUES.contains(String.valueOf(row.str('Allowed')).trim().toLowerCase());
            if (res.consentAllowed == null || res.consentAllowed == true) {
                res.consentAllowed = allowed;
            }
            if (hits.size() < 5) {
                hits.add(row.str('Regime') + '/' + row.str('Category') + ' = ' + row.str('Allowed'));
            }
        }
        if (!res.consentChecked) {
            res.consentNote = 'No consent rule matched that regime and category, so treat the use as not cleared until Legal confirms.';
            return;
        }
        res.consentNote =
            (res.consentAllowed == true ? 'Consent rules allow this use: ' : 'Consent rules do NOT allow this use: ') + String.join(hits, '; ') + '.';
    }

    static String summary(Res res, Date asOf) {
        if (!res.found) {
            return 'Segment ' + res.segmentId + ' is not in the audience feed. ' + res.consentNote;
        }
        return 'Segment ' +
            res.segmentId +
            ': ' +
            (res.definition == null ? 'no definition recorded' : res.definition) +
            ', consent basis ' +
            (res.consentBasis == null ? 'unrecorded' : res.consentBasis) +
            ', latest size ' +
            (res.latestSize == null ? 'unknown' : String.valueOf(res.latestSize)) +
            (res.sizeAsOf == null ? '' : ' as of ' + res.sizeAsOf.format()) +
            '. ' +
            (res.targetable
                ? 'Targetable.'
                : 'Not targetable yet: ' +
                  (res.latestSize == null || res.latestSize < MIN_TARGETABLE_SIZE
                      ? 'size is under the ' + MIN_TARGETABLE_SIZE + ' working minimum. '
                      : 'consent is not cleared. ')) +
            ' ' +
            res.consentNote;
    }
}
