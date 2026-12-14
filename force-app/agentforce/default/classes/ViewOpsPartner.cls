/**
 * Partner Share specialist for the View Sales Assistant orchestrator.
 * Reads revshare_terms and revshare_settlement through ViewEngineData: the agreed share terms and the
 * settlement status per month.
 *
 * Money guardrail: revenue and payable are reported exactly as the settlement feed already recorded
 * them. No share, payable or partner amount is computed here. The rev-share action (ViewRevShare) is
 * not built and needs Raghu's OK first.
 */
public with sharing class ViewOpsPartner {
    static final Set<String> SETTLED = new Set<String>{ 'paid', 'settled', 'closed', 'complete', 'completed' };

    public class Req {
        @InvocableVariable(required=true label='Partner key' description='Partner account key, e.g. A045')
        public String partnerKey;
        @InvocableVariable(label='Month' description='Settlement month as recorded in the feed, e.g. 2026-11')
        public String month;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String partnerKey;
        @InvocableVariable public Decimal sharePct;
        @InvocableVariable public String basis;
        @InvocableVariable public Integer settleDay;
        @InvocableVariable public String termsKey;
        @InvocableVariable public String settlementMonth;
        @InvocableVariable public String settlementStatus;
        @InvocableVariable(description='Revenue as recorded in the settlement feed') public Decimal reportedRevenue;
        @InvocableVariable(description='Payable as already settled in the feed, never computed here') public Decimal reportedPayable;
        @InvocableVariable public Integer settlementCount;
        @InvocableVariable public Integer openSettlementCount;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
        @InvocableVariable public String moneyNote;
    }

    @InvocableMethod(
        label='View Ops Partner'
        description='Partner share specialist: agreed rev-share terms and settlement status. Reports payable as already settled and computes no partner money.'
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
        res.settlementCount = 0;
        res.openSettlementCount = 0;
        res.partnerKey = r == null ? null : r.partnerKey;
        res.sources = ViewEngineData.sourceNote(
            new List<String>{ ViewEngineData.REVSHARE_TERMS, ViewEngineData.REVSHARE_SETTLEMENT }
        );
        res.moneyNote =
            'Revenue and payable are read exactly as the settlement feed recorded them. No share or payable is ' +
            'computed here: the rev-share action is not built and needs Raghu OK.';
        if (r == null || String.isBlank(r.partnerKey)) {
            res.summary = 'Name the partner key to read its share terms and settlements.';
            return res;
        }

        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.REVSHARE_TERMS,
            new List<String>{ 'view_key', 'partner_key', 'share_pct', 'basis', 'settle_day' },
            new Map<String, String>{ 'partner_key' => r.partnerKey },
            20
        )) {
            res.found = true;
            res.termsKey = row.str('view_key');
            res.sharePct = row.dec('share_pct');
            res.basis = row.str('basis');
            res.settleDay = row.intg('settle_day');
        }

        Map<String, String> filters = new Map<String, String>{ 'partner_key' => r.partnerKey };
        if (String.isNotBlank(r.month)) {
            filters.put('month', r.month);
        }
        String latestMonth = null;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.REVSHARE_SETTLEMENT,
            new List<String>{ 'view_key', 'partner_key', 'month', 'revenue', 'payable', 'status' },
            filters,
            200
        )) {
            res.settlementCount++;
            res.found = true;
            String status = row.str('status');
            if (String.isBlank(status) || !SETTLED.contains(status.trim().toLowerCase())) {
                res.openSettlementCount++;
            }
            String month = row.str('month');
            if (latestMonth != null && month != null && month < latestMonth) {
                continue;
            }
            latestMonth = month;
            res.settlementMonth = month;
            res.settlementStatus = status;
            res.reportedRevenue = row.dec('revenue');
            res.reportedPayable = row.dec('payable');
        }

        res.summary = summary(res);
        return res;
    }

    static String summary(Res res) {
        if (!res.found) {
            return 'No rev-share terms or settlements for partner ' + res.partnerKey + ' in the partner feeds. ' + res.moneyNote;
        }
        String s = 'Partner ' + res.partnerKey + ': ';
        s += res.sharePct == null
            ? 'no share terms recorded. '
            : 'share ' + res.sharePct + '% on ' + (res.basis == null ? 'unrecorded basis' : res.basis) +
              (res.settleDay == null ? '' : ', settles on day ' + res.settleDay) + '. ';
        if (res.settlementCount == 0) {
            s += 'No settlement rows yet.';
        } else {
            s +=
                res.settlementCount +
                ' settlement row(s), ' +
                res.openSettlementCount +
                ' not settled. Latest ' +
                res.settlementMonth +
                ': status ' +
                (res.settlementStatus == null ? 'unrecorded' : res.settlementStatus) +
                ', revenue ' +
                (res.reportedRevenue == null ? 'unrecorded' : String.valueOf(res.reportedRevenue)) +
                ', payable as settled ' +
                (res.reportedPayable == null ? 'unrecorded' : String.valueOf(res.reportedPayable)) +
                '.';
        }
        return s + ' ' + res.moneyNote;
    }
}
