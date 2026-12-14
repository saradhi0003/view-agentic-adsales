/**
 * Executive Brief specialist for the View Sales Assistant orchestrator.
 * Calls the other read-only specialists for whatever keys it is given and returns the top three
 * movers, ranked by how much they threaten revenue. Read only: no writes, no money.
 */
public with sharing class ViewOpsBrief {
    public class Req {
        @InvocableVariable(label='Account key') public String accountKey;
        @InvocableVariable(label='Line or flight key') public String lineKey;
        @InvocableVariable(label='Insertion order key for a political order') public String orderKey;
        @InvocableVariable(label='Segment id') public String segmentId;
        @InvocableVariable(label='Partner key') public String partnerKey;
        @InvocableVariable(label='Rep key') public String repKey;
        @InvocableVariable(label='Invoice key') public String invoiceKey;
        @InvocableVariable(label='As-of date') public Date asOfDate;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String headline;
        @InvocableVariable public String moverOne;
        @InvocableVariable public String moverTwo;
        @InvocableVariable public String moverThree;
        @InvocableVariable(description='Specialists this brief actually called') public String specialistsUsed;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
    }

    class Mover {
        Integer weight;
        String text;
        Mover(Integer weight, String text) {
            this.weight = weight;
            this.text = text;
        }
    }

    @InvocableMethod(
        label='View Ops Brief'
        description='Executive brief specialist: calls the read-only specialists for the keys given and returns the top three movers. Read only.'
        category='View'
    )
    public static List<Res> brief(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.found = false;
        List<String> used = new List<String>();
        List<String> tables = new List<String>();
        List<Mover> movers = new List<Mover>();
        if (r == null) {
            res.specialistsUsed = 'none';
            res.sources = 'none';
            res.headline = 'Nothing to brief on.';
            res.summary = 'Give at least one key: account, line, order, segment, partner, rep or invoice.';
            return res;
        }

        if (String.isNotBlank(r.lineKey)) {
            ViewOpsPacing.Req q = new ViewOpsPacing.Req();
            q.lineKey = r.lineKey;
            q.accountKey = r.accountKey;
            q.asOfDate = r.asOfDate;
            ViewOpsPacing.Res pacing = ViewOpsPacing.one(q);
            used.add('Delivery & Pacing');
            tables.add(pacing.sources);
            if (pacing.found == true) {
                res.found = true;
                Integer weight = pacing.paceLabel == 'behind' ? 70 : (pacing.paceLabel == 'ahead' ? 30 : 10);
                movers.add(
                    new Mover(
                        weight,
                        'Delivery: line ' + r.lineKey + ' is ' + pacing.paceLabel + ' at ' + pacing.pacingPct + '%. ' + pacing.cause
                    )
                );
            }

            ViewOpsCreativeQA.Req c = new ViewOpsCreativeQA.Req();
            c.flightKey = r.lineKey;
            c.accountKey = r.accountKey;
            ViewOpsCreativeQA.Res creative = ViewOpsCreativeQA.one(c);
            used.add('Ad Ops & Creative QA');
            tables.add(creative.sources);
            if (creative.found == true && creative.readiness != 'ready') {
                res.found = true;
                movers.add(
                    new Mover(
                        creative.readiness == 'launch blocked' ? 90 : 50,
                        'Ad ops: creative on ' + r.lineKey + ' is ' + creative.readiness + ' (' + creative.specIssueCount + ' spec issue(s), ' +
                            creative.approvalBlockedCount + ' rejected).'
                    )
                );
            }
        }

        if (String.isNotBlank(r.orderKey)) {
            ViewOpsPolitical.Req p = new ViewOpsPolitical.Req();
            p.orderKey = r.orderKey;
            p.accountKey = r.accountKey;
            ViewOpsPolitical.Res political = ViewOpsPolitical.one(p);
            used.add('Political & Compliance');
            tables.add(political.sources);
            if (political.complianceState != 'clear') {
                res.found = res.found || political.found == true;
                movers.add(
                    new Mover(
                        political.complianceState == 'blocked' ? 95 : 40,
                        'Compliance: political order ' + r.orderKey + ' is ' + political.complianceState + '. ' + political.lowestUnitRateNote
                    )
                );
            }
        }

        if (String.isNotBlank(r.segmentId)) {
            ViewOpsAudience.Req a = new ViewOpsAudience.Req();
            a.segmentId = r.segmentId;
            a.asOfDate = r.asOfDate;
            ViewOpsAudience.Res audience = ViewOpsAudience.one(a);
            used.add('Audience & Privacy');
            tables.add(audience.sources);
            if (audience.found == true) {
                res.found = true;
                if (audience.targetable != true) {
                    movers.add(new Mover(60, 'Audience: segment ' + r.segmentId + ' is not targetable. ' + audience.consentNote));
                }
            }
        }

        if (String.isNotBlank(r.invoiceKey) || String.isNotBlank(r.accountKey)) {
            ViewOpsBilling.Req b = new ViewOpsBilling.Req();
            b.invoiceKey = r.invoiceKey;
            b.accountKey = r.accountKey;
            b.asOfDate = r.asOfDate;
            ViewOpsBilling.Res billing = ViewOpsBilling.one(b);
            used.add('Billing & Reconciliation');
            tables.add(billing.sources);
            if (billing.found == true) {
                res.found = true;
                if (billing.collectionState != 'paid') {
                    movers.add(
                        new Mover(
                            billing.collectionState == 'disputed' ? 85 : (billing.daysLate > 30 ? 75 : 45),
                            'Billing: invoice ' + billing.invoiceKey + ' is ' + billing.collectionState +
                                (billing.daysLate == null || billing.daysLate == 0 ? '' : ' at ' + billing.daysLate + ' day(s) late') + '.'
                        )
                    );
                }
            }
        }

        if (String.isNotBlank(r.partnerKey)) {
            ViewOpsPartner.Req pa = new ViewOpsPartner.Req();
            pa.partnerKey = r.partnerKey;
            ViewOpsPartner.Res partner = ViewOpsPartner.one(pa);
            used.add('Partner Share');
            tables.add(partner.sources);
            if (partner.found == true) {
                res.found = true;
                if (partner.openSettlementCount > 0) {
                    movers.add(
                        new Mover(
                            35,
                            'Partner share: ' + partner.openSettlementCount + ' settlement(s) not settled for ' + r.partnerKey +
                                '. Payable is reported as settled only.'
                        )
                    );
                }
            }
        }

        if (String.isNotBlank(r.repKey)) {
            ViewOpsForecast.Req f = new ViewOpsForecast.Req();
            f.repKey = r.repKey;
            f.asOfDate = r.asOfDate;
            ViewOpsForecast.Res forecast = ViewOpsForecast.one(f);
            used.add('RevOps Forecast');
            tables.add(forecast.sources);
            if (forecast.found == true) {
                res.found = true;
                if (forecast.forecastState == 'at risk') {
                    movers.add(
                        new Mover(
                            80,
                            'Forecast: ' + r.repKey + ' commit covers ' + forecast.commitCoveragePct + '% of quota, which reads at risk.'
                        )
                    );
                }
            }
        }

        res.specialistsUsed = used.isEmpty() ? 'none' : String.join(used, ', ');
        res.sources = tables.isEmpty() ? 'none' : String.join(tables, ' | ');
        assignTopThree(movers, res);
        return res;
    }

    static void assignTopThree(List<Mover> movers, Res res) {
        List<String> top = new List<String>();
        while (top.size() < 3 && !movers.isEmpty()) {
            Integer best = 0;
            for (Integer i = 1; i < movers.size(); i++) {
                if (movers[i].weight > movers[best].weight) {
                    best = i;
                }
            }
            top.add(movers[best].text);
            movers.remove(best);
        }
        res.moverOne = top.size() > 0 ? top[0] : null;
        res.moverTwo = top.size() > 1 ? top[1] : null;
        res.moverThree = top.size() > 2 ? top[2] : null;
        if (top.isEmpty()) {
            res.headline = res.found == true ? 'Nothing is moving against us on the keys given.' : 'No data found for the keys given.';
            res.summary = res.headline + ' Specialists called: ' + res.specialistsUsed + '.';
            return;
        }
        res.headline = top[0];
        res.summary = 'Top movers: ' + String.join(top, ' ') + ' Specialists called: ' + res.specialistsUsed + '.';
    }
}
