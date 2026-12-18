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

    /**
     * Team scope: at most a few feed reads (quota + snapshots), aggregated in memory.
     * Never call explainOne per rep — Data 360 SOQL counts as callouts and N×2 blew the limit.
     */
    static Res summarizeTeam(Req r, Date asOf, Res res) {
        res.scopeApplied = 'team_default';
        String quarter = r != null && String.isNotBlank(r.quarter) ? r.quarter.trim() : DEFAULT_SHOWCASE_QUARTER;
        res.quarter = quarter;
        Date asOfSafe = asOf == null ? Date.today() : asOf;

        Map<String, String> quotaFilters = new Map<String, String>{ 'quarter' => quarter, 'kind' => 'Quota' };
        List<ViewEngineData.Row> quotas = ViewEngineData.fetch(
            ViewEngineData.QUOTA,
            new List<String>{ 'view_key', 'kind', 'rep_key', 'rep_name', 'quarter', 'quota', 'territory' },
            quotaFilters,
            100
        );
        if (quotas.isEmpty()) {
            quotas = ViewEngineData.fetch(
                ViewEngineData.QUOTA,
                new List<String>{ 'view_key', 'kind', 'rep_key', 'rep_name', 'quarter', 'quota', 'territory' },
                new Map<String, String>{ 'quarter' => quarter },
                100
            );
        }

        Map<String, ViewEngineData.Row> quotaByRep = new Map<String, ViewEngineData.Row>();
        for (ViewEngineData.Row q : quotas) {
            String kind = q.str('kind');
            if (String.isNotBlank(kind) && kind.toLowerCase() == 'territory') {
                continue;
            }
            String rk = q.str('rep_key');
            if (String.isBlank(rk) || quotaByRep.containsKey(rk)) {
                continue;
            }
            quotaByRep.put(rk, q);
        }

        // One snapshot feed read for the whole team (not one per rep).
        List<ViewEngineData.Row> snapshots = ViewEngineData.fetch(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<String>{ 'RepKey', 'Week', 'Commit', 'BestCase', 'Actual' },
            new Map<String, String>(),
            500
        );
        Map<String, ViewEngineData.Row> latestByRep = new Map<String, ViewEngineData.Row>();
        Map<String, Date> weekByRep = new Map<String, Date>();
        for (ViewEngineData.Row row : snapshots) {
            String rk = row.str('RepKey');
            Date week = row.dt('Week');
            if (String.isBlank(rk) || (week != null && week > asOfSafe)) {
                continue;
            }
            Date prior = weekByRep.get(rk);
            if (!latestByRep.containsKey(rk) || prior == null || (week != null && week >= prior)) {
                weekByRep.put(rk, week);
                latestByRep.put(rk, row);
            }
        }

        List<String> lines = new List<String>();
        Decimal teamCommit = 0;
        Decimal teamBest = 0;
        Decimal teamActual = 0;
        Decimal teamQuota = 0;
        Integer repsFound = 0;
        Date latestWeek = null;

        Set<String> ordered = new Set<String>();
        ordered.addAll(quotaByRep.keySet());
        ordered.addAll(latestByRep.keySet());
        if (ordered.isEmpty()) {
            ordered.add(DEFAULT_SHOWCASE_REP);
        }

        for (String rk : ordered) {
            ViewEngineData.Row snap = latestByRep.get(rk);
            ViewEngineData.Row quota = quotaByRep.get(rk);
            if (snap == null && quota == null) {
                continue;
            }
            Decimal commitAmt = snap == null ? null : snap.dec('Commit');
            Decimal bestAmt = snap == null ? null : snap.dec('BestCase');
            Decimal actualAmt = snap == null ? null : snap.dec('Actual');
            Decimal quotaAmt = quota == null ? null : quota.dec('quota');
            String repName = quota == null ? null : quota.str('rep_name');
            Date week = weekByRep.get(rk);

            Decimal coverage = null;
            String state = 'unknown';
            if (quotaAmt != null && quotaAmt > 0 && commitAmt != null) {
                coverage = (commitAmt / quotaAmt * 100).setScale(1, RoundingMode.HALF_UP);
                state = coverage < AT_RISK_BELOW_PCT ? 'at risk' : 'on track';
            }

            repsFound++;
            teamCommit += commitAmt == null ? 0 : commitAmt;
            teamBest += bestAmt == null ? 0 : bestAmt;
            teamActual += actualAmt == null ? 0 : actualAmt;
            teamQuota += quotaAmt == null ? 0 : quotaAmt;
            if (week != null && (latestWeek == null || week > latestWeek)) {
                latestWeek = week;
            }
            lines.add(
                (String.isBlank(repName) ? rk : repName + ' (' + rk + ')') +
                ': commit ' +
                amount(commitAmt) +
                ', best ' +
                amount(bestAmt) +
                ', actual ' +
                amount(actualAmt) +
                ', quota ' +
                amount(quotaAmt) +
                ' (' +
                humanForecast(state) +
                ')'
            );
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
        if (res.found != true) {
            res.summary =
                'No forecast snapshot or quota rows for team scope in ' +
                quarter +
                '. Name a rep key or wait for the RevOps feeds to land. ' +
                safe(res.moneyNote);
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
            humanForecast(res.forecastState) +
            '). Pipeline summary:\n' +
            safe(res.teamSummaries) +
            ' ' +
            safe(res.cpmMarginOutlook) +
            ' ' +
            safe(res.moneyNote);
        return res;
    }

    /** Fresh specialist result with non-null counters so team fan-out never hits Boolean/Integer NPEs. */
    static Res newBlankRes(Res parent) {
        Res one = new Res();
        one.found = false;
        one.snapshotCount = 0;
        one.forecastState = 'unknown';
        one.moneyNote = parent == null ? null : parent.moneyNote;
        one.sources = parent == null ? null : parent.sources;
        return one;
    }

    static Res explainOne(String repKey, String quarter, Date asOf, Res res) {
        if (res == null) {
            res = newBlankRes(null);
        }
        if (res.found == null) {
            res.found = false;
        }
        if (res.snapshotCount == null) {
            res.snapshotCount = 0;
        }
        if (String.isBlank(res.forecastState)) {
            res.forecastState = 'unknown';
        }
        res.repKey = repKey;
        res.quarter = quarter;
        Date asOfSafe = asOf == null ? Date.today() : asOf;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<String>{ 'RepKey', 'Week', 'Commit', 'BestCase', 'Actual' },
            new Map<String, String>{ 'RepKey' => repKey },
            500
        )) {
            Date week = row.dt('Week');
            if (week != null && week > asOfSafe) {
                continue;
            }
            res.snapshotCount = (res.snapshotCount == null ? 0 : res.snapshotCount) + 1;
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
        res.summary = summary(res, asOfSafe);
        return res;
    }

    static String cpmMarginNote(Res res) {
        if (res == null || res.commitCoveragePct == null) {
            return 'CPM/margin outlook: no quota coverage yet; keep list and floor discipline on open pipeline.';
        }
        if (res.forecastState == 'at risk') {
            return 'CPM/margin outlook: commit is below the ' +
                AT_RISK_BELOW_PCT +
                '% coverage bar — protect rate-card CPM on open pipeline (no margin figure is invented here).';
        }
        return 'CPM/margin outlook: commit coverage is on track versus quota; keep list and floor discipline (no margin figure is invented here).';
    }

    static String summary(Res res, Date asOf) {
        if (res == null) {
            return 'No forecast result.';
        }
        Date asOfSafe = asOf == null ? Date.today() : asOf;
        if (res.found != true) {
            return 'No forecast snapshot or quota row for rep ' +
                safe(res.repKey) +
                ' in the RevOps feeds. ' +
                safe(res.moneyNote);
        }
        String s = 'Rep ' + (String.isBlank(res.repName) ? safe(res.repKey) : res.repName + ' (' + safe(res.repKey) + ')');
        if (String.isNotBlank(res.territory)) {
            s += ', territory ' + res.territory;
        }
        Integer snaps = res.snapshotCount == null ? 0 : res.snapshotCount;
        s += res.snapshotWeek == null
            ? ': no snapshot week recorded'
            : ': week of ' + res.snapshotWeek.format() + ' (latest of ' + snaps + ' on or before ' + asOfSafe.format() + ')';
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
            s += 'Commit covers ' + res.commitCoveragePct + '% of quota, so the quarter reads ' + safe(res.forecastState) + '. ';
        } else {
            s += 'No quota on file, so attainment cannot be read. ';
        }
        return s + safe(res.cpmMarginOutlook) + ' ' + safe(res.moneyNote);
    }

    static String amount(Decimal v) {
        if (v == null) {
            return 'unrecorded';
        }
        Decimal abs = v.abs();
        String sign = v < 0 ? '-' : '';
        if (abs >= 1000000) {
            return sign + '$' + (abs / 1000000).setScale(2, RoundingMode.HALF_UP) + 'M';
        }
        if (abs >= 1000) {
            return sign + '$' + (abs / 1000).setScale(0, RoundingMode.HALF_UP) + 'K';
        }
        return sign + '$' + String.valueOf(abs.setScale(2, RoundingMode.HALF_UP));
    }

    static String safe(String value) {
        return value == null ? '' : value;
    }

    static String humanForecast(String state) {
        if (state == 'at risk') {
            return 'At Risk';
        }
        if (state == 'on track') {
            return 'On Track';
        }
        return String.isBlank(state) ? 'Unknown' : state;
    }
}
