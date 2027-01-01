/**
 * Delivery and Pacing specialist for the View Sales Assistant orchestrator.
 * Reads view_delivery_log, view_measurement and makegood through ViewEngineData and explains the
 * pacing it finds: percent, cause, and an in-kind make-good proposal in impressions.
 *
 * Default / first-turn scope: when lineKey is blank, summarizes active CTV and Display flights from
 * the delivery feed (demo showcase keys plus any other recent lines). No product code is required.
 *
 * Money guardrail: this action never computes a credit, refund or any currency amount. The credit
 * action (ViewMakegoodCredit) is not built and needs Raghu's OK first.
 */
public with sharing class ViewOpsPacing {
    public static final Decimal BEHIND_BELOW = 90;
    public static final Decimal AHEAD_ABOVE = 110;
    public static final Decimal MEASUREMENT_GAP_FLAG_PCT = 5;
    public static final Decimal LOW_VIEWABILITY_PCT = 70;
    public static final Decimal HIGH_FREQUENCY = 4;

    /** Showcase defaults: grounded fictional CTV / Display flights. Seeded by scripts/demo/seed_showcase.py. */
    public static final List<String> DEFAULT_CTV_LINES = new List<String>{ 'FL_ACURA_CTV', 'FL0110' };
    public static final List<String> DEFAULT_DISPLAY_LINES = new List<String>{ 'FL_ACURA_DISP', 'FL0002' };

    public class Req {
        @InvocableVariable(label='Line or flight key' description='Optional. View key of one line. Leave blank for active CTV & Display scope.')
        public String lineKey;
        @InvocableVariable(label='Account name or key')
        public String accountKey;
        @InvocableVariable(label='Product family' description='Optional filter for default scope: CTV, Display, or all. Defaults to all.')
        public String productFamily;
        @InvocableVariable(label='As-of date' description='Delivery on or before this date. Defaults to today.')
        public Date asOfDate;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String lineKey;
        @InvocableVariable public String scopeApplied;
        @InvocableVariable public Decimal pacingPct;
        @InvocableVariable(description='behind, on_track, ahead or not_started') public String paceLabel;
        @InvocableVariable public Integer expectedImpressions;
        @InvocableVariable public Integer deliveredImpressions;
        @InvocableVariable public Integer shortfallImpressions;
        @InvocableVariable public Decimal avgFrequency;
        @InvocableVariable public Decimal measurementGapPct;
        @InvocableVariable public Decimal viewabilityPct;
        @InvocableVariable public String measurementVendor;
        @InvocableVariable public String cause;
        @InvocableVariable public String makegoodStatus;
        @InvocableVariable public String makegoodRemedy;
        @InvocableVariable(description='In-kind impressions only, never a credit amount') public String makegoodProposal;
        @InvocableVariable public String moneyNote;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
        @InvocableVariable(description='Multi-flight overview when default scope is used') public String flightSummaries;
    }

    @InvocableMethod(
        label='View Ops Pacing'
        description='Delivery and pacing specialist: pacing percent, the cause, and an in-kind make-good proposal in impressions. Leave lineKey blank for active CTV & Display. Never computes a credit or refund.'
        category='View'
    )
    public static List<Res> explain(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    /** Transaction cache: showcase chat + getLiveState both call default scope in one request. */
    @TestVisible
    static Map<String, Res> activeScopeCache = new Map<String, Res>();

    public static Res one(Req r) {
        Res res = new Res();
        res.lineKey = r == null ? null : r.lineKey;
        res.found = false;
        res.expectedImpressions = 0;
        res.deliveredImpressions = 0;
        res.shortfallImpressions = 0;
        res.paceLabel = 'not_started';
        res.scopeApplied = 'single';
        res.sources = ViewEngineData.sourceNote(
            new List<String>{ ViewEngineData.DELIVERY_LOG, ViewEngineData.MEASUREMENT, ViewEngineData.MAKEGOOD }
        );
        res.moneyNote =
            'In-kind impressions only. Credit and refund amounts are not computed here; ' +
            'any dollar figure must come from a priced invoice already on file.';
        Date asOf = r == null || r.asOfDate == null ? Date.today() : r.asOfDate;
        if (r == null || String.isBlank(r.lineKey)) {
            String family = r == null || String.isBlank(r.productFamily) ? 'all' : r.productFamily.trim().toLowerCase();
            String cacheKey = family + '|' + String.valueOf(asOf);
            if (activeScopeCache.containsKey(cacheKey)) {
                return activeScopeCache.get(cacheKey);
            }
            Res active = summarizeActive(r, asOf, res);
            activeScopeCache.put(cacheKey, active);
            return active;
        }
        return explainOne(r.lineKey.trim(), asOf, res);
    }

    /**
     * Default scope: ONE delivery-log read (+ optional bulk measurement/makegood), aggregated in memory.
     * Never call explainOne per flight — Data 360/external SOQL counts toward the callout limit, and a
     * per-line loop blew past 100 callouts on view-af when paired with getLiveState.
     */
    static Res summarizeActive(Req r, Date asOf, Res res) {
        res.scopeApplied = 'active_ctv_display';
        String family = r == null || String.isBlank(r.productFamily) ? 'all' : r.productFamily.trim().toLowerCase();
        Set<String> preferred = new Set<String>();
        if (family == 'ctv' || family == 'all') {
            preferred.addAll(DEFAULT_CTV_LINES);
        }
        if (family == 'display' || family == 'all') {
            preferred.addAll(DEFAULT_DISPLAY_LINES);
        }

        // Single feed read for the whole active scope (Data 360 SOQL = callout).
        List<ViewEngineData.Row> deliveryRows = ViewEngineData.fetch(
            ViewEngineData.DELIVERY_LOG,
            new List<String>{ 'LineKey', 'Date', 'Expected', 'Delivered', 'AvgFrequency' },
            new Map<String, String>(),
            500
        );

        Map<String, Decimal> expectedByKey = new Map<String, Decimal>();
        Map<String, Decimal> deliveredByKey = new Map<String, Decimal>();
        List<String> discovered = new List<String>();
        for (ViewEngineData.Row row : deliveryRows) {
            String lk = row.str('LineKey');
            Date day = row.dt('Date');
            if (String.isBlank(lk) || (day != null && day > asOf)) {
                continue;
            }
            // Prefer showcase keys; otherwise keep lines that match the requested product family.
            if (!preferred.contains(lk) && !familyMatches(lk, family)) {
                continue;
            }
            if (!expectedByKey.containsKey(lk)) {
                expectedByKey.put(lk, 0);
                deliveredByKey.put(lk, 0);
                if (!preferred.contains(lk)) {
                    discovered.add(lk);
                }
            }
            Decimal e = row.dec('Expected');
            Decimal d = row.dec('Delivered');
            expectedByKey.put(lk, expectedByKey.get(lk) + (e == null ? 0 : e));
            deliveredByKey.put(lk, deliveredByKey.get(lk) + (d == null ? 0 : d));
        }

        List<String> keys = new List<String>();
        for (String k : preferred) {
            if (expectedByKey.containsKey(k)) {
                keys.add(k);
            }
        }
        for (String k : discovered) {
            if (keys.size() >= 12) {
                break;
            }
            if (!keys.contains(k)) {
                keys.add(k);
            }
        }

        List<String> lines = new List<String>();
        Integer foundCount = 0;
        Decimal totalExpected = 0;
        Decimal totalDelivered = 0;
        for (String key : keys) {
            Decimal expected = expectedByKey.containsKey(key) ? expectedByKey.get(key) : 0;
            Decimal delivered = deliveredByKey.containsKey(key) ? deliveredByKey.get(key) : 0;
            if (expected == 0 && delivered == 0) {
                continue;
            }
            foundCount++;
            totalExpected += expected;
            totalDelivered += delivered;
            Decimal pct = expected > 0 ? (delivered / expected * 100).setScale(1, RoundingMode.HALF_UP) : null;
            String pace = pct == null
                ? 'not_started'
                : (pct < BEHIND_BELOW ? 'behind' : (pct > AHEAD_ABOVE ? 'ahead' : 'on_track'));
            lines.add(
                familyFor(key) +
                ' ' +
                key +
                ': ' +
                (pct == null ? 'unknown' : String.valueOf(pct) + '%') +
                ' (' +
                humanPace(pace) +
                '), delivered ' +
                formatInt(delivered.intValue()) +
                ' / expected ' +
                formatInt(expected.intValue())
            );
        }

        // Default scope skips per-line measurement/makegood reads on purpose: those were 2×N
        // Data 360 callouts. Single-line explainOne still loads them when a lineKey is named.

        res.flightSummaries = lines.isEmpty() ? '' : String.join(lines, '\n');
        res.found = foundCount > 0;
        res.expectedImpressions = totalExpected.intValue();
        res.deliveredImpressions = totalDelivered.intValue();
        if (totalExpected > 0) {
            res.pacingPct = (totalDelivered / totalExpected * 100).setScale(1, RoundingMode.HALF_UP);
            res.paceLabel = res.pacingPct < BEHIND_BELOW ? 'behind' : (res.pacingPct > AHEAD_ABOVE ? 'ahead' : 'on_track');
            if (totalDelivered < totalExpected) {
                res.shortfallImpressions = (totalExpected - totalDelivered).intValue();
            }
        }
        if (!res.found) {
            res.cause =
                'No delivery rows for active CTV/Display flights as of ' +
                asOf.format() +
                '. Name a line key or wait for delivery to land in Data 360.';
            res.makegoodProposal = 'No make-good needed until delivery is on file.';
            res.summary = res.cause + ' ' + res.moneyNote;
            return res;
        }
        res.cause = 'Active CTV and Display flights summarized from Data 360 delivery (default scope).';
        res.makegoodProposal =
            res.shortfallImpressions != null && res.shortfallImpressions > 0
                ? 'Combined shortfall ' +
                  formatInt(res.shortfallImpressions) +
                  ' impressions across active lines. Offer in-kind bonus impressions only; no credit amount.'
                : 'No combined make-good needed on the active-scope read.';
        res.summary =
            'Active CTV & Display pacing as of ' +
            asOf.format() +
            ': overall ' +
            (res.pacingPct == null ? 'unknown' : String.valueOf(res.pacingPct) + '%') +
            ' (' +
            humanPace(res.paceLabel) +
            '), delivered ' +
            formatInt(res.deliveredImpressions) +
            ' against ' +
            formatInt(res.expectedImpressions) +
            ' expected. Flights:\n' +
            res.flightSummaries +
            ' ' +
            res.makegoodProposal;
        return res;
    }

    static Boolean familyMatches(String lineKey, String family) {
        if (family == 'all') {
            return true;
        }
        String label = familyFor(lineKey).toLowerCase();
        return label == family;
    }

    static String formatInt(Integer value) {
        if (value == null) {
            return '0';
        }
        String digits = String.valueOf(value);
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

    static String familyFor(String lineKey) {
        if (DEFAULT_CTV_LINES.contains(lineKey) || (lineKey != null && lineKey.toUpperCase().contains('CTV'))) {
            return 'CTV';
        }
        if (DEFAULT_DISPLAY_LINES.contains(lineKey) || (lineKey != null && lineKey.toUpperCase().contains('DISP'))) {
            return 'Display';
        }
        return 'Flight';
    }

    static String humanPace(String paceLabel) {
        if (paceLabel == 'behind') {
            return 'Behind';
        }
        if (paceLabel == 'ahead') {
            return 'Ahead';
        }
        if (paceLabel == 'on_track') {
            return 'On Track';
        }
        if (paceLabel == 'not_started') {
            return 'Not Started';
        }
        return String.isBlank(paceLabel) ? 'Unknown' : paceLabel;
    }

    static Res explainOne(String lineKey, Date asOf, Res res) {
        res.lineKey = lineKey;
        Decimal expected = 0;
        Decimal delivered = 0;
        Decimal frequencySum = 0;
        Integer frequencyCount = 0;
        Integer dayCount = 0;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.DELIVERY_LOG,
            new List<String>{ 'LineKey', 'Date', 'Expected', 'Delivered', 'Completion', 'AvgFrequency' },
            new Map<String, String>{ 'LineKey' => lineKey },
            1000
        )) {
            Date day = row.dt('Date');
            if (day != null && day > asOf) {
                continue;
            }
            dayCount++;
            Decimal e = row.dec('Expected');
            Decimal d = row.dec('Delivered');
            expected += e == null ? 0 : e;
            delivered += d == null ? 0 : d;
            Decimal f = row.dec('AvgFrequency');
            if (f != null) {
                frequencySum += f;
                frequencyCount++;
            }
        }
        res.expectedImpressions = expected.intValue();
        res.deliveredImpressions = delivered.intValue();
        if (frequencyCount > 0) {
            res.avgFrequency = (frequencySum / frequencyCount).setScale(2, RoundingMode.HALF_UP);
        }
        if (dayCount > 0) {
            res.found = true;
        }
        if (expected > 0) {
            res.pacingPct = (delivered / expected * 100).setScale(1, RoundingMode.HALF_UP);
            res.paceLabel = res.pacingPct < BEHIND_BELOW ? 'behind' : (res.pacingPct > AHEAD_ABOVE ? 'ahead' : 'on_track');
            if (delivered < expected) {
                res.shortfallImpressions = (expected - delivered).intValue();
            }
        }

        readMeasurement(lineKey, asOf, res);
        readMakegood(lineKey, res);
        res.cause = cause(res, dayCount);
        res.summary = summary(res, asOf);
        return res;
    }

    static void readMeasurement(String lineKey, Date asOf, Res res) {
        Date latest = null;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.MEASUREMENT,
            new List<String>{ 'LineKey', 'Week', 'Vendor', 'FirstPartyImps', 'ThirdPartyImps', 'GapPct', 'Viewability' },
            new Map<String, String>{ 'LineKey' => lineKey },
            500
        )) {
            Date week = row.dt('Week');
            if (week != null && week > asOf) {
                continue;
            }
            if (latest != null && week != null && week < latest) {
                continue;
            }
            latest = week;
            res.measurementVendor = row.str('Vendor');
            res.measurementGapPct = scaleOrNull(row.dec('GapPct'), 1);
            res.viewabilityPct = asPercent(row.dec('Viewability'));
        }
    }

    static void readMakegood(String lineKey, Res res) {
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.MAKEGOOD,
            new List<String>{ 'view_key', 'flight_key', 'shortfall_imps', 'remedy', 'status' },
            new Map<String, String>{ 'flight_key' => lineKey },
            50
        )) {
            res.makegoodStatus = row.str('status');
            res.makegoodRemedy = row.str('remedy');
            Integer shortfall = row.intg('shortfall_imps');
            if (shortfall != null && shortfall > res.shortfallImpressions) {
                res.shortfallImpressions = shortfall;
            }
        }
        if (res.shortfallImpressions != null && res.shortfallImpressions > 0) {
            res.makegoodProposal =
                'Offer ' +
                res.shortfallImpressions +
                ' bonus impressions in the next available window (in kind). No credit or refund amount is proposed.';
        } else {
            res.makegoodProposal = 'No make-good needed on the delivery read so far.';
        }
    }

    static String cause(Res res, Integer dayCount) {
        if (dayCount == 0) {
            return 'No delivery rows for this line yet, so pacing cannot be judged. Check that the line is live and the delivery feed is mapped.';
        }
        if (res.measurementGapPct != null && res.measurementGapPct >= MEASUREMENT_GAP_FLAG_PCT) {
            return 'Third-party measurement gap of ' +
                res.measurementGapPct +
                '% against ' +
                (res.measurementVendor == null ? 'the vendor count' : res.measurementVendor) +
                ': first-party delivery reads higher than the vendor, so reconcile the tags before any make-good.';
        }
        if (res.viewabilityPct != null && res.viewabilityPct < LOW_VIEWABILITY_PCT) {
            return 'Viewability is ' + res.viewabilityPct + '%, below the ' + LOW_VIEWABILITY_PCT + '% working assumption, which holds back billable delivery.';
        }
        if (res.avgFrequency != null && res.avgFrequency > HIGH_FREQUENCY) {
            return 'Average frequency is ' + res.avgFrequency + ', so frequency capping is throttling reach on this line.';
        }
        if (res.paceLabel == 'behind') {
            return 'Under-delivering against the straight-line goal; no measurement or frequency flag explains it, so check inventory and targeting breadth.';
        }
        if (res.paceLabel == 'ahead') {
            return 'Delivering ahead of the straight-line goal; watch for an early finish and unsold tail.';
        }
        return 'Delivery is tracking the straight-line goal.';
    }

    static String summary(Res res, Date asOf) {
        if (!res.found) {
            return 'No delivery logged for line ' + res.lineKey + ' as of ' + asOf.format() + '. ' + res.cause;
        }
        String s =
            'Line ' +
            res.lineKey +
            ' is pacing ' +
            (res.pacingPct == null ? 'unknown' : String.valueOf(res.pacingPct) + '%') +
            ' (' +
            res.paceLabel +
            ') as of ' +
            asOf.format() +
            ': delivered ' +
            res.deliveredImpressions +
            ' against ' +
            res.expectedImpressions +
            ' expected impressions. Cause: ' +
            res.cause;
        if (String.isNotBlank(res.makegoodStatus)) {
            s += ' Existing make-good: ' + res.makegoodStatus + (String.isBlank(res.makegoodRemedy) ? '' : ' (' + res.makegoodRemedy + ')') + '.';
        }
        return s + ' ' + res.makegoodProposal;
    }

    static Decimal scaleOrNull(Decimal v, Integer places) {
        return v == null ? null : v.setScale(places, RoundingMode.HALF_UP);
    }

    /** Feed stores viewability either as a ratio (0.72) or a percent (72). Report a percent either way. */
    static Decimal asPercent(Decimal v) {
        if (v == null) {
            return null;
        }
        return (v <= 1 ? v * 100 : v).setScale(1, RoundingMode.HALF_UP);
    }
}
