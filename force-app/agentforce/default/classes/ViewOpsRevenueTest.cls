/**
 * Revenue-side specialists: ViewOpsPartner, ViewOpsBilling, ViewOpsForecast and the ViewOpsBrief
 * roll-up. Every Data 360 read goes through the ViewEngineData stub.
 */
@IsTest
private class ViewOpsRevenueTest {
    static final Date AS_OF = Date.newInstance(2026, 12, 10);

    @IsTest
    static void partnerReadsTermsAndLatestSettlement() {
        ViewEngineData.stub(
            ViewEngineData.REVSHARE_TERMS,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'RST001',
                    'partner_key' => 'A045',
                    'share_pct' => 30,
                    'basis' => 'net revenue',
                    'settle_day' => 15
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.REVSHARE_SETTLEMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'RSS001',
                    'partner_key' => 'A045',
                    'month' => '2026-10',
                    'revenue' => 100000,
                    'payable' => 30000,
                    'status' => 'Paid'
                },
                new Map<String, Object>{
                    'view_key' => 'RSS002',
                    'partner_key' => 'A045',
                    'month' => '2026-11',
                    'revenue' => 120000,
                    'payable' => 36000,
                    'status' => 'Open'
                }
            }
        );
        ViewOpsPartner.Req r = new ViewOpsPartner.Req();
        r.partnerKey = 'A045';
        ViewOpsPartner.Res res = ViewOpsPartner.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(30, res.sharePct.intValue());
        System.assertEquals(15, res.settleDay);
        System.assertEquals(2, res.settlementCount);
        System.assertEquals(1, res.openSettlementCount);
        System.assertEquals('2026-11', res.settlementMonth, 'latest month wins');
        System.assertEquals(36000, res.reportedPayable.intValue(), 'payable is read, not computed');
        System.assert(res.moneyNote.contains('No share or payable is computed here'));
        System.assert(res.summary.contains('payable as settled'));

        ViewOpsPartner.Req oneMonth = new ViewOpsPartner.Req();
        oneMonth.partnerKey = 'A045';
        oneMonth.month = '2026-10';
        ViewOpsPartner.Res filtered = ViewOpsPartner.one(oneMonth);
        System.assertEquals(1, filtered.settlementCount);
        System.assertEquals(0, filtered.openSettlementCount);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void partnerWithoutTermsOrKey() {
        ViewOpsPartner.Req r = new ViewOpsPartner.Req();
        r.partnerKey = 'A999';
        ViewOpsPartner.Res missing = ViewOpsPartner.check(new List<ViewOpsPartner.Req>{ r })[0];
        System.assertEquals(false, missing.found);
        System.assert(missing.summary.contains('No rev-share terms'));

        ViewEngineData.stub(
            ViewEngineData.REVSHARE_TERMS,
            new List<Map<String, Object>>{ new Map<String, Object>{ 'view_key' => 'RST9', 'partner_key' => 'A046' } }
        );
        ViewOpsPartner.Req noSettlements = new ViewOpsPartner.Req();
        noSettlements.partnerKey = 'A046';
        ViewOpsPartner.Res res = ViewOpsPartner.one(noSettlements);
        System.assertEquals(true, res.found);
        System.assert(res.summary.contains('no share terms recorded'), res.summary);
        System.assert(res.summary.contains('No settlement rows yet'));
        ViewEngineData.clearStubs();

        ViewOpsPartner.Res blank = ViewOpsPartner.one(new ViewOpsPartner.Req());
        System.assert(blank.summary.contains('Name the partner key'));
        System.assertEquals(false, ViewOpsPartner.one(null).found);
    }

    @IsTest
    static void billingReadsPaidInvoiceWithDaysLateFromTheFeed() {
        ViewEngineData.stub(
            ViewEngineData.INVOICE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'INV0101',
                    'bill_to_account_key' => 'A007',
                    'erp_invoice_id' => 'ERP-1',
                    'invoice_date' => '2026-10-01',
                    'due_date' => '2026-10-31',
                    'amount' => 84000,
                    'net_due' => 84000,
                    'status' => 'Paid'
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.PAYMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'PAY1',
                    'invoice_key' => 'INV0101',
                    'payment_date' => '2026-11-05',
                    'amount' => 84000,
                    'method' => 'ACH',
                    'days_late' => 5
                }
            }
        );
        ViewOpsBilling.Req r = new ViewOpsBilling.Req();
        r.invoiceKey = 'INV0101';
        r.asOfDate = AS_OF;
        ViewOpsBilling.Res res = ViewOpsBilling.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(true, res.paid);
        System.assertEquals(5, res.daysLate, 'days late comes from the payment feed');
        System.assertEquals('paid', res.collectionState);
        System.assertEquals(84000, res.invoiceAmount.intValue(), 'amount is read as issued');
        System.assertEquals('ACH', res.paymentMethod);
        System.assertEquals(0, res.openInvoiceCount);
        System.assert(res.moneyNote.contains('Nothing is summed, netted'));
        System.assert(res.summary.contains('5 day(s) late'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void billingComputesDaysPastDueFromTheDueDateOnly() {
        ViewEngineData.stub(
            ViewEngineData.INVOICE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'INV0202',
                    'bill_to_account_key' => 'A008',
                    'invoice_date' => '2026-10-02',
                    'due_date' => '2026-11-01',
                    'amount' => 42000,
                    'status' => 'Open'
                }
            }
        );
        ViewOpsBilling.Req r = new ViewOpsBilling.Req();
        r.invoiceKey = 'INV0202';
        r.asOfDate = AS_OF;
        ViewOpsBilling.Res res = ViewOpsBilling.one(r);
        System.assertEquals(false, res.paid);
        System.assertEquals(39, res.daysLate, 'date arithmetic from the due date, no money');
        System.assertEquals('overdue', res.collectionState);
        System.assertEquals(1, res.openInvoiceCount);
        System.assert(res.summary.contains('39 day(s) past due'));

        ViewOpsBilling.Req beforeDue = new ViewOpsBilling.Req();
        beforeDue.invoiceKey = 'INV0202';
        beforeDue.asOfDate = Date.newInstance(2026, 10, 15);
        ViewOpsBilling.Res open = ViewOpsBilling.one(beforeDue);
        System.assertEquals(0, open.daysLate);
        System.assertEquals('open', open.collectionState);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void billingFlagsDisputedAndListsCreditMemosWithoutTotalling() {
        ViewEngineData.stub(
            ViewEngineData.INVOICE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'INV0303',
                    'bill_to_account_key' => 'A009',
                    'invoice_date' => '2026-11-01',
                    'due_date' => '2026-12-01',
                    'amount' => 10000,
                    'disputed' => true,
                    'status' => 'Open'
                },
                new Map<String, Object>{
                    'view_key' => 'INV0304',
                    'bill_to_account_key' => 'A009',
                    'invoice_date' => '2026-09-01',
                    'due_date' => '2026-10-01',
                    'amount' => 5000,
                    'status' => 'Paid'
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.CREDIT_MEMO,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'CM1', 'invoice_key' => 'INV0303', 'reason' => 'short delivery', 'amount' => 1200 },
                new Map<String, Object>{ 'view_key' => 'CM2', 'invoice_key' => 'INV0303' }
            }
        );
        ViewOpsBilling.Req r = new ViewOpsBilling.Req();
        r.accountKey = 'A009';
        r.asOfDate = AS_OF;
        ViewOpsBilling.Res res = ViewOpsBilling.one(r);

        System.assertEquals('INV0303', res.invoiceKey, 'latest invoice date wins on the account path');
        System.assertEquals(2, res.invoicesRead);
        System.assertEquals(1, res.openInvoiceCount);
        System.assertEquals(true, res.disputed);
        System.assertEquals('disputed', res.collectionState);
        System.assertEquals(2, res.creditMemoCount);
        System.assert(res.creditMemoReasons.contains('short delivery'));
        System.assert(res.creditMemoReasons.contains('no reason recorded'));
        System.assert(res.summary.contains('as issued'), 'credit memo amounts are quoted as issued, never totalled');
        System.assert(res.summary.contains('2 invoices read'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void billingWithoutInvoiceOrKey() {
        ViewOpsBilling.Req r = new ViewOpsBilling.Req();
        r.invoiceKey = 'INV9999';
        ViewOpsBilling.Res missing = ViewOpsBilling.check(new List<ViewOpsBilling.Req>{ r })[0];
        System.assertEquals(false, missing.found);
        System.assertEquals('unknown', missing.collectionState);
        System.assert(missing.summary.contains('No invoice found'));

        ViewOpsBilling.Res blank = ViewOpsBilling.one(new ViewOpsBilling.Req());
        System.assert(blank.summary.contains('Name the invoice key'));
        System.assertEquals(false, ViewOpsBilling.one(null).found);
    }

    @IsTest
    static void forecastReadsLatestSnapshotAgainstQuota() {
        ViewEngineData.stub(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RepKey' => 'U012', 'Week' => '2026-11-30', 'Commit' => 800000, 'BestCase' => 950000, 'Actual' => 600000 },
                new Map<String, Object>{ 'RepKey' => 'U012', 'Week' => '2026-12-07', 'Commit' => 900000, 'BestCase' => 1000000, 'Actual' => 700000 },
                new Map<String, Object>{ 'RepKey' => 'U012', 'Week' => '2026-12-28', 'Commit' => 1, 'BestCase' => 1, 'Actual' => 1 }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.QUOTA,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'Q1',
                    'kind' => 'quota',
                    'rep_key' => 'U012',
                    'rep_name' => 'Dana Reyes',
                    'quarter' => '2026-Q4',
                    'quota' => 1000000,
                    'territory' => 'West'
                }
            }
        );
        ViewOpsForecast.Req r = new ViewOpsForecast.Req();
        r.repKey = 'U012';
        r.asOfDate = AS_OF;
        ViewOpsForecast.Res res = ViewOpsForecast.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(2, res.snapshotCount, 'future weeks are excluded');
        System.assertEquals(Date.newInstance(2026, 12, 7), res.snapshotWeek);
        System.assertEquals(900000, res.commitAmount.intValue());
        System.assertEquals(70.0, res.attainmentPct);
        System.assertEquals(90.0, res.commitCoveragePct);
        System.assertEquals('on track', res.forecastState);
        System.assertEquals('Dana Reyes', res.repName);
        System.assertEquals('2026-Q4', res.quarter, 'quarter is taken from the quota row when not given');
        System.assert(res.moneyNote.contains('no currency amount is created'));
        System.assert(res.summary.contains('Attainment 70.0%'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void forecastAtRiskAndWithoutQuota() {
        ViewEngineData.stub(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RepKey' => 'U013', 'Week' => '2026-12-07', 'Commit' => 500000, 'BestCase' => 700000, 'Actual' => 300000 }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.QUOTA,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'rep_key' => 'U013', 'rep_name' => 'Sam Ortiz', 'quarter' => '2026-Q4', 'quota' => 1000000 }
            }
        );
        ViewOpsForecast.Req r = new ViewOpsForecast.Req();
        r.repKey = 'U013';
        r.quarter = '2026-Q4';
        r.asOfDate = AS_OF;
        ViewOpsForecast.Res risk = ViewOpsForecast.one(r);
        System.assertEquals(50.0, risk.commitCoveragePct);
        System.assertEquals('at risk', risk.forecastState);
        System.assert(risk.summary.contains('at risk'));
        ViewEngineData.clearStubs();

        ViewEngineData.stub(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RepKey' => 'U014', 'Week' => '2026-12-07', 'Commit' => 500000, 'Actual' => 300000 }
            }
        );
        ViewOpsForecast.Req noQuota = new ViewOpsForecast.Req();
        noQuota.repKey = 'U014';
        noQuota.asOfDate = AS_OF;
        ViewOpsForecast.Res res = ViewOpsForecast.one(noQuota);
        System.assertEquals(null, res.attainmentPct);
        System.assertEquals('unknown', res.forecastState);
        System.assert(res.summary.contains('No quota on file'));
        ViewEngineData.clearStubs();

        ViewOpsForecast.Res missing = ViewOpsForecast.check(new List<ViewOpsForecast.Req>{ noQuota })[0];
        System.assertEquals(false, missing.found);
        System.assert(missing.summary.contains('No forecast snapshot'));

        ViewOpsForecast.Res blank = ViewOpsForecast.one(new ViewOpsForecast.Req());
        System.assertEquals('team_default', blank.scopeApplied);
        System.assert(blank.summary.contains('No forecast snapshot or quota rows for team scope'), blank.summary);
        System.assertEquals(false, ViewOpsForecast.one(null).found);
    }

    @IsTest
    static void forecastTeamDefaultScopeUsesQ2() {
        ViewEngineData.stub(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'RepKey' => 'U001',
                    'Week' => '2026-06-01',
                    'Commit' => 420000,
                    'BestCase' => 500000,
                    'Actual' => 210000
                },
                new Map<String, Object>{
                    'RepKey' => 'U002',
                    'Week' => '2026-06-01',
                    'Commit' => 380000,
                    'BestCase' => 450000,
                    'Actual' => 190000
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.QUOTA,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'QT-U001-2026Q2',
                    'kind' => 'Quota',
                    'rep_key' => 'U001',
                    'rep_name' => 'Maya Chen',
                    'quarter' => '2026-Q2',
                    'quota' => 500000,
                    'territory' => 'Hyderabad Metro'
                },
                new Map<String, Object>{
                    'view_key' => 'QT-U002-2026Q2',
                    'kind' => 'Quota',
                    'rep_key' => 'U002',
                    'rep_name' => 'Jordan Lee',
                    'quarter' => '2026-Q2',
                    'quota' => 450000,
                    'territory' => 'Bay Area'
                }
            }
        );
        ViewOpsForecast.Req r = new ViewOpsForecast.Req();
        r.asOfDate = Date.newInstance(2026, 6, 15);
        ViewOpsForecast.Res res = ViewOpsForecast.one(r);
        System.assertEquals(true, res.found);
        System.assertEquals('team_default', res.scopeApplied);
        System.assertEquals('2026-Q2', res.quarter);
        System.assertEquals(800000, res.commitAmount.intValue());
        System.assertEquals(950000, res.quotaAmount.intValue());
        System.assert(res.teamSummaries.contains('Maya Chen'), res.teamSummaries);
        System.assert(res.cpmMarginOutlook.contains('CPM/margin outlook'), res.cpmMarginOutlook);
        System.assert(res.summary.contains('Team RevOps forecast'), res.summary);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void briefRanksTheTopThreeMoversAcrossSpecialists() {
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'LineKey' => 'F0101', 'Date' => '2026-12-01', 'Expected' => 1000, 'Delivered' => 500, 'AvgFrequency' => 2 }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.CREATIVE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'CR1', 'flight_key' => 'F0101', 'spec_status' => 'Pass', 'approval_status' => 'Rejected' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.POLITICAL_RECORD,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'PR1', 'insertion_order_key' => 'IO0007', 'sponsor_type' => 'Candidate', 'status' => 'Active' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.INVOICE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'INV1',
                    'bill_to_account_key' => 'A007',
                    'invoice_date' => '2026-10-01',
                    'due_date' => '2026-10-15',
                    'amount' => 1000,
                    'status' => 'Open'
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.REVSHARE_SETTLEMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'RSS1', 'partner_key' => 'A045', 'month' => '2026-11', 'payable' => 10, 'status' => 'Open' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.SEGMENT,
            new List<Map<String, Object>>{ new Map<String, Object>{ 'SegmentId' => 'SEG1', 'Definition' => 'tiny', 'ConsentBasis' => 'first_party' } }
        );
        ViewEngineData.stub(
            ViewEngineData.SEGMENT_SIZE,
            new List<Map<String, Object>>{ new Map<String, Object>{ 'SegmentId' => 'SEG1', 'Date' => '2026-12-01', 'Size' => 10 } }
        );
        ViewEngineData.stub(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RepKey' => 'U012', 'Week' => '2026-12-07', 'Commit' => 100, 'Actual' => 50 }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.QUOTA,
            new List<Map<String, Object>>{ new Map<String, Object>{ 'rep_key' => 'U012', 'quota' => 1000, 'rep_name' => 'Dana Reyes' } }
        );

        ViewOpsBrief.Req r = new ViewOpsBrief.Req();
        r.accountKey = 'A007';
        r.lineKey = 'F0101';
        r.orderKey = 'IO0007';
        r.segmentId = 'SEG1';
        r.partnerKey = 'A045';
        r.repKey = 'U012';
        r.asOfDate = AS_OF;
        ViewOpsBrief.Res res = ViewOpsBrief.brief(new List<ViewOpsBrief.Req>{ r })[0];

        System.assertEquals(true, res.found);
        System.assertEquals(7, res.specialistsUsed.split(', ').size(), 'every specialist with a key is called');
        System.assertNotEquals(null, res.moverOne);
        System.assertNotEquals(null, res.moverTwo);
        System.assertNotEquals(null, res.moverThree);
        System.assert(res.headline.contains('Compliance'), 'blocked compliance outranks the rest: ' + res.headline);
        System.assert(res.summary.contains('Top movers:'));
        System.assert(res.summary.contains('Specialists called:'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void briefWithNothingMovingAndWithNoKeys() {
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'LineKey' => 'F0202', 'Date' => '2026-12-01', 'Expected' => 1000, 'Delivered' => 1000, 'AvgFrequency' => 1 }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.CREATIVE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'CR2', 'flight_key' => 'F0202', 'spec_status' => 'Pass', 'approval_status' => 'Approved' }
            }
        );
        ViewOpsBrief.Req quiet = new ViewOpsBrief.Req();
        quiet.lineKey = 'F0202';
        quiet.asOfDate = AS_OF;
        ViewOpsBrief.Res res = ViewOpsBrief.one(quiet);
        System.assertEquals(true, res.found);
        System.assert(res.moverOne.contains('on_track'), res.moverOne);
        System.assertEquals(null, res.moverTwo, 'a healthy line is the only mover');
        System.assertEquals(null, res.moverThree);
        ViewEngineData.clearStubs();

        ViewOpsBrief.Res empty = ViewOpsBrief.one(new ViewOpsBrief.Req());
        System.assertEquals(false, empty.found);
        System.assertEquals('none', empty.specialistsUsed);
        System.assert(empty.headline.contains('No data found'));

        ViewOpsBrief.Res nullReq = ViewOpsBrief.one(null);
        System.assertEquals(false, nullReq.found);
        System.assert(nullReq.summary.contains('Give at least one key'));
    }
}
