/**
 * RevOps Forecast specialist for the View Sales Assistant orchestrator.
 * Reads view_forecast_snapshot and quota through ViewEngineData: the latest commit, best case and
 * actual for a rep against the quota on file.
 *
 * Money guardrail: commit, best case, actual and quota are reported exactly as the feeds recorded
 * them. Only percentages are derived; no currency amount is created, netted or forecast here.
 */
public with sharing class ViewOpsForecast {
    public static final Decimal AT_RISK_BELOW_PCT = 90;

    public class Req {
        @InvocableVariable(required=true label='Rep key' description='Rep key as used in the forecast and quota feeds, e.g. U012')
        public String repKey;
        @InvocableVariable(label='Quarter' description='Quota quarter as recorded, e.g. 2026-Q4')
        public String quarter;
        @InvocableVariable(label='As-of date' description='Latest snapshot week on or before this date. Defaults to today.')
        public Date asOfDate;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String repKey;
        @InvocableVariable public String repName;
        @InvocableVariable public String territory;
        @InvocableVariable public String quarter;
        @InvocableVariable public Date snapshotWeek;
        @InvocableVariable(description='Commit as recorded in the forecast snapshot') public Decimal commitAmount;
        @InvocableVariable(description='Best case as recorded in the forecast snapshot') public Decimal bestCaseAmount;
        @InvocableVariable(description='Actual as recorded in the forecast snapshot') public Decimal actualAmount;
        @InvocableVariable(description='Quota as recorded in the quota feed') public Decimal quotaAmount;
        @InvocableVariable(description='Actual over quota, percent') public Decimal attainmentPct;
        @InvocableVariable(description='Commit over quota, percent') public Decimal commitCoveragePct;
        @InvocableVariable public Integer snapshotCount;
        @InvocableVariable(description='on track, at risk or unknown') public String forecastState;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
        @InvocableVariable public String moneyNote;
    }

    @InvocableMethod(
        label='View Ops Forecast'
        description='RevOps forecast specialist: latest commit, best case and actual for a rep against quota, with attainment as a percent. Creates no currency amount.'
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
        res.snapshotCount = 0;
        res.forecastState = 'unknown';
        res.repKey = r == null ? null : r.repKey;
        res.quarter = r == null ? null : r.quarter;
        res.sources = ViewEngineData.sourceNote(new List<String>{ ViewEngineData.FORECAST_SNAPSHOT, ViewEngineData.QUOTA });
        res.moneyNote =
            'Commit, best case, actual and quota are read as recorded in the forecast and quota feeds. Only ' +
            'percentages are derived here; no currency amount is created or forecast by this action.';
        if (r == null || String.isBlank(r.repKey)) {
            res.summary = 'Name the rep key to read the forecast and quota.';
            return res;
        }
        Date asOf = r.asOfDate == null ? Date.today() : r.asOfDate;

        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<String>{ 'RepKey', 'Week', 'Commit', 'BestCase', 'Actual' },
            new Map<String, String>{ 'RepKey' => r.repKey },
            500
        )) {
            Date week = row.dt('Week');
            if (week != null && week > asOf) {
                continue;
            }
            res.snapshotCount++;
            res.found = true;
            if (res.snapshotWeek != null && week != null && week < res.snapshotWeek) {
                continue;
            }
            res.snapshotWeek = week;
            res.commitAmount = row.dec('Commit');
            res.bestCaseAmount = row.dec('BestCase');
            res.actualAmount = row.dec('Actual');
        }

        Map<String, String> quotaFilters = new Map<String, String>{ 'rep_key' => r.repKey };
        if (String.isNotBlank(r.quarter)) {
            quotaFilters.put('quarter', r.quarter);
        }
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.QUOTA,
            new List<String>{ 'view_key', 'kind', 'rep_key', 'rep_name', 'quarter', 'quota', 'territory' },
            quotaFilters,
            50
        )) {
            res.found = true;
            res.repName = row.str('rep_name');
            res.territory = row.str('territory');
            res.quotaAmount = row.dec('quota');
            if (String.isBlank(res.quarter)) {
                res.quarter = row.str('quarter');
            }
        }

        if (res.quotaAmount != null && res.quotaAmount > 0) {
            if (res.actualAmount != null) {
                res.attainmentPct = (res.actualAmount / res.quotaAmount * 100).setScale(1, RoundingMode.HALF_UP);
            }
            if (res.commitAmount != null) {
                res.commitCoveragePct = (res.commitAmount / res.quotaAmount * 100).setScale(1, RoundingMode.HALF_UP);
            }
        }
        if (res.commitCoveragePct != null) {
            res.forecastState = res.commitCoveragePct < AT_RISK_BELOW_PCT ? 'at risk' : 'on track';
        }
        res.summary = summary(res, asOf);
        return res;
    }

    static String summary(Res res, Date asOf) {
        if (!res.found) {
            return 'No forecast snapshot or quota row for rep ' + res.repKey + ' in the RevOps feeds. ' + res.moneyNote;
        }
        String s = 'Rep ' + (String.isBlank(res.repName) ? res.repKey : res.repName + ' (' + res.repKey + ')');
        if (String.isNotBlank(res.territory)) {
            s += ', territory ' + res.territory;
        }
        s += res.snapshotWeek == null
            ? ': no snapshot week recorded'
            : ': week of ' + res.snapshotWeek.format() + ' (latest of ' + res.snapshotCount + ' on or before ' + asOf.format() + ')';
        s +=
            '. Commit ' +
            amount(res.commitAmount) +
            ', best case ' +
            amount(res.bestCaseAmount) +
            ', actual ' +
            amount(res.actualAmount) +
            ', quota ' +
            amount(res.quotaAmount) +
            (String.isBlank(res.quarter) ? '' : ' for ' + res.quarter) +
            '. ';
        if (res.attainmentPct != null) {
            s += 'Attainment ' + res.attainmentPct + '% of quota. ';
        }
        if (res.commitCoveragePct != null) {
            s += 'Commit covers ' + res.commitCoveragePct + '% of quota, so the quarter reads ' + res.forecastState + '. ';
        } else {
            s += 'No quota on file, so attainment cannot be read. ';
        }
        return s + res.moneyNote;
    }

    static String amount(Decimal v) {
        return v == null ? 'unrecorded' : String.valueOf(v);
    }
}
