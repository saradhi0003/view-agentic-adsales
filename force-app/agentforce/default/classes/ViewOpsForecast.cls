/**
 * RevOps Forecast specialist for the View Sales Assistant orchestrator.
 * Reads view_forecast_snapshot and quota through ViewEngineData: the latest commit, best case and
 * actual for a rep against the quota on file.
 *
 * Default / first-turn scope: when repKey is blank, summarizes the team for the requested quarter
 * (defaults to the current showcase quarter 2026-Q2) including pipeline-style commit vs quota and a
 * CPM/margin outlook note that never invents a currency amount.
 *
 * Money guardrail: commit, best case, actual and quota are reported exactly as the feeds recorded
 * them. Only percentages are derived; no currency amount is created, netted or forecast here.
 */
public with sharing class ViewOpsForecast {
    public static final Decimal AT_RISK_BELOW_PCT = 90;
    public static final String DEFAULT_SHOWCASE_QUARTER = '2026-Q2';
    public static final String DEFAULT_SHOWCASE_REP = 'U001';

    public class Req {
        @InvocableVariable(label='Rep key' description='Optional. Rep key as used in the forecast and quota feeds, e.g. U012. Leave blank for team / Q2 default scope.')
        public String repKey;
        @InvocableVariable(label='Quarter' description='Quota quarter as recorded, e.g. 2026-Q2. Defaults to 2026-Q2 for team scope.')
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
        @InvocableVariable public String scopeApplied;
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
        @InvocableVariable(description='Team roll-up lines when default scope is used') public String teamSummaries;
        @InvocableVariable(description='Read-only CPM / margin outlook note; never invents a number') public String cpmMarginOutlook;
    }

    @InvocableMethod(
        label='View Ops Forecast'
        description='RevOps forecast specialist: latest commit, best case and actual against quota. Leave repKey blank for team Q2 default scope. Creates no currency amount.'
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
        res.scopeApplied = 'single';
        res.repKey = r == null ? null : r.repKey;
        res.quarter = r == null ? null : r.quarter;
        res.sources = ViewEngineData.sourceNote(new List<String>{ ViewEngineData.FORECAST_SNAPSHOT, ViewEngineData.QUOTA });
        res.moneyNote =
            'Commit, best case, actual and quota are read as recorded in the forecast and quota feeds. Only ' +
            'percentages are derived here; no currency amount is created or forecast by this action.';
        Date asOf = r == null || r.asOfDate == null ? Date.today() : r.asOfDate;
        if (r == null || String.isBlank(r.repKey)) {
            return summarizeTeam(r, asOf, res);
        }
        return explainOne(r.repKey.trim(), r.quarter, asOf, res);
    }

    static Res summarizeTeam(Req r, Date asOf, Res res) {
        res.scopeApplied = 'team_default';
        String quarter = r != null && String.isNotBlank(r.quarter) ? r.quarter.trim() : DEFAULT_SHOWCASE_QUARTER;
        res.quarter = quarter;

        Map<String, String> quotaFilters = new Map<String, String>{ 'quarter' => quarter, 'kind' => 'Quota' };
        List<ViewEngineData.Row> quotas = ViewEngineData.fetch(
            ViewEngineData.QUOTA,
            new List<String>{ 'view_key', 'kind', 'rep_key', 'rep_name', 'quarter', 'quota', 'territory' },
            quotaFilters,
            100
        );
        // Some feeds store kind lower-case or omit it; fall back to quarter-only.
        if (quotas.isEmpty()) {
            quotas = ViewEngineData.fetch(
                ViewEngineData.QUOTA,
                new List<String>{ 'view_key', 'kind', 'rep_key', 'rep_name', 'quarter', 'quota', 'territory' },
                new Map<String, String>{ 'quarter' => quarter },
                100
            );
        }

        List<String> lines = new List<String>();
        Decimal teamCommit = 0;
        Decimal teamBest = 0;
        Decimal teamActual = 0;
        Decimal teamQuota = 0;
        Integer repsFound = 0;
        Date latestWeek = null;

        Set<String> repKeys = new Set<String>();
        for (ViewEngineData.Row q : quotas) {
            String kind = q.str('kind');
            if (String.isNotBlank(kind) && kind.toLowerCase() == 'territory') {
                continue;
            }
            String rk = q.str('rep_key');
            if (String.isBlank(rk) || repKeys.contains(rk)) {
                continue;
            }
            repKeys.add(rk);
            Res one = new Res();
            one.moneyNote = res.moneyNote;
            one.sources = res.sources;
            explainOne(rk, quarter, asOf, one);
            if (!one.found) {
                continue;
            }
            repsFound++;
            teamCommit += one.commitAmount == null ? 0 : one.commitAmount;
            teamBest += one.bestCaseAmount == null ? 0 : one.bestCaseAmount;
            teamActual += one.actualAmount == null ? 0 : one.actualAmount;
            teamQuota += one.quotaAmount == null ? 0 : one.quotaAmount;
            if (one.snapshotWeek != null && (latestWeek == null || one.snapshotWeek > latestWeek)) {
                latestWeek = one.snapshotWeek;
            }
            lines.add(
                (String.isBlank(one.repName) ? rk : one.repName + ' (' + rk + ')') +
                ': commit ' +
                amount(one.commitAmount) +
                ', best ' +
                amount(one.bestCaseAmount) +
                ', actual ' +
                amount(one.actualAmount) +
                ', quota ' +
                amount(one.quotaAmount) +
                ' (' +
                one.forecastState +
                ')'
            );
        }

        // Showcase fallback: if the quarter feed is empty, still try the default demo rep.
        if (repsFound == 0) {
            Res demo = new Res();
            demo.moneyNote = res.moneyNote;
            demo.sources = res.sources;
            explainOne(DEFAULT_SHOWCASE_REP, quarter, asOf, demo);
            if (demo.found) {
                repsFound = 1;
                teamCommit = demo.commitAmount == null ? 0 : demo.commitAmount;
                teamBest = demo.bestCaseAmount == null ? 0 : demo.bestCaseAmount;
                teamActual = demo.actualAmount == null ? 0 : demo.actualAmount;
                teamQuota = demo.quotaAmount == null ? 0 : demo.quotaAmount;
                latestWeek = demo.snapshotWeek;
                lines.add(
                    (String.isBlank(demo.repName) ? DEFAULT_SHOWCASE_REP : demo.repName) +
                    ' (' +
                    DEFAULT_SHOWCASE_REP +
                    '): commit ' +
                    amount(demo.commitAmount) +
                    ', quota ' +
                    amount(demo.quotaAmount)
                );
            }
        }

        res.teamSummaries = lines.isEmpty() ? '' : String.join(lines, '\n');
        res.found = repsFound > 0;
        res.repKey = 'TEAM';
        res.repName = 'View team';
        res.commitAmount = teamCommit;
        res.bestCaseAmount = teamBest;
        res.actualAmount = teamActual;
        res.quotaAmount = teamQuota;
        res.snapshotWeek = latestWeek;
        res.snapshotCount = repsFound;
        if (teamQuota > 0) {
            res.attainmentPct = (teamActual / teamQuota * 100).setScale(1, RoundingMode.HALF_UP);
            res.commitCoveragePct = (teamCommit / teamQuota * 100).setScale(1, RoundingMode.HALF_UP);
            res.forecastState = res.commitCoveragePct < AT_RISK_BELOW_PCT ? 'at risk' : 'on track';
        }
        res.cpmMarginOutlook = cpmMarginNote(res);
        if (!res.found) {
            res.summary =
                'No forecast snapshot or quota rows for team scope in ' +
                quarter +
                '. Seed with scripts/demo/seed_showcase.py or name a rep key. ' +
                res.moneyNote;
            return res;
        }
        res.summary =
            'Team RevOps forecast for ' +
            quarter +
            ' (default scope, ' +
            repsFound +
            ' reps): commit ' +
            amount(teamCommit) +
            ', best case ' +
            amount(teamBest) +
            ', actual ' +
            amount(teamActual) +
            ', quota ' +
            amount(teamQuota) +
            '. Attainment ' +
            (res.attainmentPct == null ? 'n/a' : String.valueOf(res.attainmentPct) + '%') +
            '; commit covers ' +
            (res.commitCoveragePct == null ? 'n/a' : String.valueOf(res.commitCoveragePct) + '%') +
            ' of quota (' +
            res.forecastState +
            '). Pipeline summary:\n' +
            res.teamSummaries +
            ' ' +
            res.cpmMarginOutlook +
            ' ' +
            res.moneyNote;
        return res;
    }

    static Res explainOne(String repKey, String quarter, Date asOf, Res res) {
        res.repKey = repKey;
        res.quarter = quarter;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<String>{ 'RepKey', 'Week', 'Commit', 'BestCase', 'Actual' },
            new Map<String, String>{ 'RepKey' => repKey },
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

        Map<String, String> quotaFilters = new Map<String, String>{ 'rep_key' => repKey };
        if (String.isNotBlank(quarter)) {
            quotaFilters.put('quarter', quarter);
        }
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.QUOTA,
            new List<String>{ 'view_key', 'kind', 'rep_key', 'rep_name', 'quarter', 'quota', 'territory' },
            quotaFilters,
            50
        )) {
            String kind = row.str('kind');
            if (String.isNotBlank(kind) && kind.toLowerCase() == 'territory') {
                continue;
            }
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
        res.cpmMarginOutlook = cpmMarginNote(res);
        res.summary = summary(res, asOf);
        return res;
    }

    static String cpmMarginNote(Res res) {
        if (res.commitCoveragePct == null) {
            return 'CPM/margin outlook: no quota coverage yet; any unit price must still come from price_lines.';
        }
        if (res.forecastState == 'at risk') {
            return 'CPM/margin outlook: commit is below the ' +
                AT_RISK_BELOW_PCT +
                '% coverage bar, so protect rate-card CPM on open pipeline (use price_lines for any number; no margin is computed here).';
        }
        return 'CPM/margin outlook: commit coverage is on track versus quota; keep list/floor discipline via get_rate_card and price_lines (no margin figure is invented here).';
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
        return s + res.cpmMarginOutlook + ' ' + res.moneyNote;
    }

    static String amount(Decimal v) {
        return v == null ? 'unrecorded' : String.valueOf(v);
    }
}
