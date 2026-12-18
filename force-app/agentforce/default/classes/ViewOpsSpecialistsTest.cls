/**
 * Delivery-side specialists: ViewOpsPacing, ViewOpsCreativeQA, ViewOpsPolitical, ViewOpsAudience.
 * Every Data 360 read goes through the ViewEngineData stub, so no DLO has to exist in the org.
 */
@IsTest
private class ViewOpsSpecialistsTest {
    static final Date AS_OF = Date.newInstance(2026, 12, 10);

    static void stubDelivery(Integer expected, Integer delivered, Decimal frequency) {
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'LineKey' => 'F0101',
                    'Date' => '2026-12-01',
                    'Expected' => expected,
                    'Delivered' => delivered,
                    'Completion' => 0.5,
                    'AvgFrequency' => frequency
                },
                new Map<String, Object>{
                    'LineKey' => 'F0101',
                    'Date' => '2026-12-31',
                    'Expected' => 999999,
                    'Delivered' => 0,
                    'AvgFrequency' => frequency
                }
            }
        );
    }

    @IsTest
    static void pacingBehindProposesInKindMakegoodOnly() {
        stubDelivery(1000000, 700000, 2);
        ViewEngineData.stub(
            ViewEngineData.MAKEGOOD,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'MG001',
                    'flight_key' => 'F0101',
                    'shortfall_imps' => 400000,
                    'remedy' => 'bonus impressions',
                    'status' => 'Open'
                }
            }
        );
        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        r.lineKey = 'F0101';
        r.asOfDate = AS_OF;
        ViewOpsPacing.Res res = ViewOpsPacing.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(70.0, res.pacingPct, 'rows after the as-of date are excluded');
        System.assertEquals('behind', res.paceLabel);
        System.assertEquals(400000, res.shortfallImpressions, 'the larger of the delivery gap and the recorded shortfall');
        System.assertEquals('Open', res.makegoodStatus);
        System.assert(res.makegoodProposal.contains('bonus impressions'), 'in-kind remedy');
        System.assert(res.makegoodProposal.contains('No credit or refund amount'), 'never proposes money');
        System.assert(res.moneyNote.contains('not computed here'));
        System.assert(!res.moneyNote.contains('Raghu OK'), res.moneyNote);
        System.assert(!res.moneyNote.contains('price_lines'), res.moneyNote);
        System.assert(res.summary.contains('70'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void pacingNamesMeasurementGapAsTheCause() {
        stubDelivery(1000, 800, 1.5);
        ViewEngineData.stub(
            ViewEngineData.MEASUREMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'LineKey' => 'F0101',
                    'Week' => '2026-11-23',
                    'Vendor' => 'DoubleVerify',
                    'GapPct' => 1,
                    'Viewability' => 0.95
                },
                new Map<String, Object>{
                    'LineKey' => 'F0101',
                    'Week' => '2026-12-07',
                    'Vendor' => 'IAS',
                    'GapPct' => 12.4,
                    'Viewability' => 0.91
                },
                new Map<String, Object>{
                    'LineKey' => 'F0101',
                    'Week' => '2026-12-28',
                    'Vendor' => 'Ignored future week',
                    'GapPct' => 99,
                    'Viewability' => 0.1
                }
            }
        );
        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        r.lineKey = 'F0101';
        r.asOfDate = AS_OF;
        ViewOpsPacing.Res res = ViewOpsPacing.one(r);

        System.assertEquals('IAS', res.measurementVendor, 'latest week on or before the as-of date');
        System.assertEquals(12.4, res.measurementGapPct);
        System.assertEquals(91.0, res.viewabilityPct, 'ratio is reported as a percent');
        System.assert(res.cause.contains('measurement gap'), res.cause);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void pacingFlagsLowViewabilityThenFrequency() {
        stubDelivery(1000, 950, 1);
        ViewEngineData.stub(
            ViewEngineData.MEASUREMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'LineKey' => 'F0101', 'Week' => '2026-12-07', 'Vendor' => 'IAS', 'GapPct' => 1, 'Viewability' => 55 }
            }
        );
        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        r.lineKey = 'F0101';
        r.asOfDate = AS_OF;
        ViewOpsPacing.Res low = ViewOpsPacing.one(r);
        System.assertEquals(55.0, low.viewabilityPct, 'a percent stays a percent');
        System.assert(low.cause.contains('Viewability'), low.cause);

        ViewEngineData.clearStubs();
        stubDelivery(1000, 950, 6);
        ViewOpsPacing.Res frequent = ViewOpsPacing.one(r);
        System.assertEquals('on_track', frequent.paceLabel);
        System.assert(frequent.cause.contains('frequency'), frequent.cause);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void pacingAheadAndOnTrack() {
        stubDelivery(1000, 1500, 1);
        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        r.lineKey = 'F0101';
        r.asOfDate = AS_OF;
        ViewOpsPacing.Res ahead = ViewOpsPacing.one(r);
        System.assertEquals('ahead', ahead.paceLabel);
        System.assert(ahead.cause.contains('ahead'), ahead.cause);
        System.assertEquals(0, ahead.shortfallImpressions);
        System.assert(ahead.makegoodProposal.contains('No make-good needed'));

        ViewEngineData.clearStubs();
        stubDelivery(1000, 1000, 1);
        ViewOpsPacing.Res onTrack = ViewOpsPacing.one(r);
        System.assertEquals('on_track', onTrack.paceLabel);
        System.assert(onTrack.cause.contains('straight-line goal'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void pacingWithoutDeliveryOrKey() {
        ViewOpsPacing.Req blank = new ViewOpsPacing.Req();
        ViewOpsPacing.Res noKey = ViewOpsPacing.one(blank);
        System.assertEquals(false, noKey.found);
        System.assertEquals('active_ctv_display', noKey.scopeApplied);
        System.assert(noKey.summary.contains('No delivery rows for active CTV/Display'), noKey.summary);
        System.assertEquals(false, ViewOpsPacing.one(null).found);

        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        r.lineKey = 'F9999';
        List<ViewOpsPacing.Res> batch = ViewOpsPacing.explain(new List<ViewOpsPacing.Req>{ r });
        System.assertEquals(1, batch.size());
        System.assertEquals(false, batch[0].found);
        System.assert(batch[0].cause.contains('No delivery rows'), batch[0].cause);
        System.assert(batch[0].summary.contains('No delivery logged'));
    }

    @IsTest
    static void pacingDefaultScopeSummarizesActiveCtvAndDisplay() {
        ViewEngineData.clearStubs();
        ViewOpsPacing.activeScopeCache.clear();
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'LineKey' => 'FL_ACURA_CTV',
                    'Date' => '2026-12-01',
                    'Expected' => 100000,
                    'Delivered' => 72000,
                    'AvgFrequency' => 2
                },
                new Map<String, Object>{
                    'LineKey' => 'FL_ACURA_DISP',
                    'Date' => '2026-12-01',
                    'Expected' => 50000,
                    'Delivered' => 48000,
                    'AvgFrequency' => 1.5
                }
            }
        );
        ViewEngineData.queryInvocations = 0;
        Integer calloutsBefore = Limits.getCallouts();
        ViewOpsPacing.Req r = new ViewOpsPacing.Req();
        r.asOfDate = AS_OF;
        ViewOpsPacing.Res res = ViewOpsPacing.one(r);
        // Showcase chat then getLiveState must not re-query the feed.
        ViewOpsPacing.Res again = ViewOpsPacing.one(r);
        System.assertEquals(true, res.found);
        System.assertEquals('active_ctv_display', res.scopeApplied);
        System.assert(res.flightSummaries.contains('FL_ACURA_CTV'), res.flightSummaries);
        System.assert(res.flightSummaries.contains('FL_ACURA_DISP'), res.flightSummaries);
        System.assert(res.flightSummaries.contains('72,000') || res.flightSummaries.contains('72000'), res.flightSummaries);
        // Stub Expected is 100000 + 50000; Delivered is 72000 + 48000.
        System.assertEquals(150000, res.expectedImpressions);
        System.assertEquals(72000 + 48000, res.deliveredImpressions);
        System.assert(res.summary.contains('Active CTV & Display'), res.summary);
        System.assertEquals(
            true,
            ViewEngineData.queryInvocations <= 3,
            'default pacing must bulk-read, not query per flight; got ' + ViewEngineData.queryInvocations
        );
        System.assertEquals(
            true,
            Limits.getCallouts() - calloutsBefore <= 10,
            'Ad Ops default pacing must stay well under the callout limit; used ' +
            (Limits.getCallouts() - calloutsBefore)
        );
        System.assertEquals(res.pacingPct, again.pacingPct, 'transaction cache should reuse the active-scope result');
        ViewEngineData.clearStubs();
        ViewOpsPacing.activeScopeCache.clear();
    }

    @IsTest
    static void creativeQaFlagsSpecApprovalAndBrandSafety() {
        ViewEngineData.stub(
            ViewEngineData.CREATIVE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'CR001',
                    'flight_key' => 'F0101',
                    'language' => 'en',
                    'length_sec' => 30,
                    'spec_status' => 'Pass',
                    'approval_status' => 'Approved'
                },
                new Map<String, Object>{
                    'view_key' => 'CR002',
                    'flight_key' => 'F0101',
                    'language' => 'es',
                    'length_sec' => 15,
                    'spec_status' => 'Bitrate too high',
                    'approval_status' => 'Pending'
                },
                new Map<String, Object>{
                    'view_key' => 'CR003',
                    'flight_key' => 'F0101',
                    'spec_status' => 'Pass',
                    'approval_status' => 'Rejected'
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.BRAND_SAFETY_RULE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RuleId' => 'BS1', 'Category' => 'Gambling', 'Tier' => 1, 'Action' => 'Block' },
                new Map<String, Object>{ 'RuleId' => 'BS2', 'Category' => 'News', 'Tier' => 2, 'Action' => 'Allow' }
            }
        );
        ViewOpsCreativeQA.Req r = new ViewOpsCreativeQA.Req();
        r.flightKey = 'F0101';
        r.brandSafetyCategory = 'Gambling';
        ViewOpsCreativeQA.Res res = ViewOpsCreativeQA.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(3, res.creativeCount);
        System.assertEquals(1, res.specIssueCount);
        System.assertEquals(1, res.approvalPendingCount);
        System.assertEquals(1, res.approvalBlockedCount);
        System.assertEquals('launch blocked', res.readiness);
        System.assert(res.brandSafetyAction.contains('Block'), res.brandSafetyAction);
        System.assert(res.brandSafetyAction.contains('tier 1'));
        System.assert(res.specIssues.contains('CR002'));
        System.assert(res.languages.contains('es'));
        System.assert(res.lengths.contains('30s'));
        System.assert(res.summary.contains('launch blocked'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void creativeQaReadyAndAtRiskAndMissing() {
        ViewEngineData.stub(
            ViewEngineData.CREATIVE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'CR010',
                    'flight_key' => 'F0202',
                    'spec_status' => 'Pass',
                    'approval_status' => 'Approved'
                }
            }
        );
        ViewOpsCreativeQA.Req ready = new ViewOpsCreativeQA.Req();
        ready.flightKey = 'F0202';
        ViewOpsCreativeQA.Res readyRes = ViewOpsCreativeQA.one(ready);
        System.assertEquals('ready', readyRes.readiness);
        System.assertEquals('none', readyRes.specIssues);
        System.assertEquals('none', readyRes.blockingRules);
        System.assertEquals('none recorded', readyRes.languages);

        ViewEngineData.clearStubs();
        ViewEngineData.stub(
            ViewEngineData.CREATIVE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'CR011', 'flight_key' => 'F0202', 'spec_status' => 'Wrong aspect ratio', 'approval_status' => 'Approved' }
            }
        );
        System.assertEquals('launch at risk', ViewOpsCreativeQA.one(ready).readiness);
        ViewEngineData.clearStubs();

        ViewOpsCreativeQA.Res missing = ViewOpsCreativeQA.check(new List<ViewOpsCreativeQA.Req>{ ready })[0];
        System.assertEquals(false, missing.found);
        System.assertEquals('unknown', missing.readiness);
        System.assert(missing.summary.contains('No creative rows'));

        ViewOpsCreativeQA.Res blank = ViewOpsCreativeQA.one(new ViewOpsCreativeQA.Req());
        System.assert(blank.summary.contains('Name the flight'));
        System.assertEquals(false, ViewOpsCreativeQA.one(null).found);
    }

    @IsTest
    static void politicalClearsOnlyWithDisclosureAndPriceLinesCheck() {
        ViewEngineData.stub(
            ViewEngineData.POLITICAL_RECORD,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'PR001',
                    'insertion_order_key' => 'IO0007',
                    'sponsor_type' => 'Candidate',
                    'window' => '60-day general',
                    'disclosure' => 'Filed',
                    'rate_check' => 'LUR applied',
                    'status' => 'Active'
                }
            }
        );
        ViewOpsPolitical.Req r = new ViewOpsPolitical.Req();
        r.orderKey = 'IO0007';
        r.pricedNetUnitPrice = 33.60;
        r.lowestUnitRate = 34.00;
        ViewOpsPolitical.Res ok = ViewOpsPolitical.one(r);
        System.assertEquals(true, ok.found);
        System.assertEquals(true, ok.disclosureOnFile);
        System.assertEquals(true, ok.lowestUnitRateChecked);
        System.assertEquals(true, ok.lowestUnitRateOk);
        System.assertEquals('clear', ok.complianceState);
        System.assert(ok.moneyNote.contains('No rate is looked up or computed here'));
        System.assert(ok.summary.contains('Candidate'));

        r.pricedNetUnitPrice = 40.00;
        ViewOpsPolitical.Res tooHigh = ViewOpsPolitical.one(r);
        System.assertEquals(false, tooHigh.lowestUnitRateOk);
        System.assertEquals('blocked', tooHigh.complianceState);
        System.assert(tooHigh.lowestUnitRateNote.contains('re-run price_lines'));

        ViewOpsPolitical.Req unpriced = new ViewOpsPolitical.Req();
        unpriced.orderKey = 'IO0007';
        ViewOpsPolitical.Res review = ViewOpsPolitical.one(unpriced);
        System.assertEquals(false, review.lowestUnitRateChecked);
        System.assertEquals('needs review', review.complianceState);
        System.assert(review.lowestUnitRateNote.contains('Call price_lines first'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void politicalBlocksMissingDisclosureAndHoldAndFallsBackToViewKey() {
        ViewEngineData.stub(
            ViewEngineData.POLITICAL_RECORD,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'PR002',
                    'insertion_order_key' => 'IO0008',
                    'sponsor_type' => 'Issue group',
                    'window' => '45-day primary',
                    'rate_check' => 'none',
                    'status' => 'On hold'
                }
            }
        );
        ViewOpsPolitical.Req byViewKey = new ViewOpsPolitical.Req();
        byViewKey.orderKey = 'PR002';
        byViewKey.pricedNetUnitPrice = 30;
        byViewKey.lowestUnitRate = 33.60;
        ViewOpsPolitical.Res res = ViewOpsPolitical.one(byViewKey);
        System.assertEquals(true, res.found, 'falls back to view_key when the order key does not match');
        System.assertEquals(false, res.disclosureOnFile);
        System.assertEquals('blocked', res.complianceState);
        System.assert(res.summary.contains('NOT on file'));
        ViewEngineData.clearStubs();

        ViewOpsPolitical.Res missing = ViewOpsPolitical.check(new List<ViewOpsPolitical.Req>{ byViewKey })[0];
        System.assertEquals(false, missing.found);
        System.assertEquals('needs review', missing.complianceState);
        System.assert(missing.summary.contains('No political record'));

        ViewOpsPolitical.Res blank = ViewOpsPolitical.one(new ViewOpsPolitical.Req());
        System.assert(blank.summary.contains('Name the insertion order'));
        System.assertEquals(false, ViewOpsPolitical.one(null).found);
    }

    @IsTest
    static void audienceTargetableWhenSizedAndConsented() {
        ViewEngineData.stub(
            ViewEngineData.SEGMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'SegmentId' => 'SEG012', 'Definition' => 'Coffee buyers, 30 day', 'ConsentBasis' => 'first_party_optin' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.SEGMENT_SIZE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'SegmentId' => 'SEG012', 'Date' => '2026-12-01', 'Size' => 40000 },
                new Map<String, Object>{ 'SegmentId' => 'SEG012', 'Date' => '2026-12-09', 'Size' => 52000 },
                new Map<String, Object>{ 'SegmentId' => 'SEG012', 'Date' => '2026-12-20', 'Size' => 1 }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.CONSENT_RULE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RuleId' => 'CR1', 'Regime' => 'CCPA', 'Category' => 'Retail', 'Allowed' => 'true' }
            }
        );
        ViewOpsAudience.Req r = new ViewOpsAudience.Req();
        r.segmentId = 'SEG012';
        r.asOfDate = AS_OF;
        r.regime = 'CCPA';
        r.category = 'Retail';
        ViewOpsAudience.Res res = ViewOpsAudience.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(52000, res.latestSize, 'latest size on or before the as-of date');
        System.assertEquals(Date.newInstance(2026, 12, 9), res.sizeAsOf);
        System.assertEquals(true, res.consentChecked);
        System.assertEquals(true, res.consentAllowed);
        System.assertEquals(true, res.targetable);
        System.assert(res.summary.contains('Targetable'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void audienceBlocksOnConsentSizeAndMissingRule() {
        ViewEngineData.stub(
            ViewEngineData.SEGMENT,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'SegmentId' => 'SEG099', 'Definition' => 'Health interest', 'ConsentBasis' => 'first_party_optin' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.SEGMENT_SIZE,
            new List<Map<String, Object>>{ new Map<String, Object>{ 'SegmentId' => 'SEG099', 'Date' => '2026-12-01', 'Size' => 120 } }
        );
        ViewEngineData.stub(
            ViewEngineData.CONSENT_RULE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'RuleId' => 'CR9', 'Regime' => 'CCPA', 'Category' => 'Health', 'Allowed' => 'false' }
            }
        );
        ViewOpsAudience.Req r = new ViewOpsAudience.Req();
        r.segmentId = 'SEG099';
        r.asOfDate = AS_OF;
        r.regime = 'CCPA';
        r.category = 'Health';
        ViewOpsAudience.Res denied = ViewOpsAudience.one(r);
        System.assertEquals(false, denied.consentAllowed);
        System.assertEquals(false, denied.targetable);
        System.assert(denied.consentNote.contains('do NOT allow'));
        System.assert(denied.summary.contains('under the'), denied.summary);

        ViewOpsAudience.Req noRule = new ViewOpsAudience.Req();
        noRule.segmentId = 'SEG099';
        noRule.asOfDate = AS_OF;
        noRule.regime = 'GDPR';
        ViewOpsAudience.Res unmatched = ViewOpsAudience.one(noRule);
        System.assertEquals(false, unmatched.consentChecked);
        System.assert(unmatched.consentNote.contains('not cleared'));

        ViewOpsAudience.Req noRegime = new ViewOpsAudience.Req();
        noRegime.segmentId = 'SEG099';
        ViewOpsAudience.Res basisOnly = ViewOpsAudience.one(noRegime);
        System.assert(basisOnly.consentNote.contains('No consent rule checked'));
        ViewEngineData.clearStubs();

        ViewOpsAudience.Res missing = ViewOpsAudience.check(new List<ViewOpsAudience.Req>{ r })[0];
        System.assertEquals(false, missing.found);
        System.assert(missing.summary.contains('not in the audience feed'));

        ViewOpsAudience.Res blank = ViewOpsAudience.one(new ViewOpsAudience.Req());
        System.assert(blank.summary.contains('Name the segment id'));
        System.assertEquals(false, ViewOpsAudience.one(null).found);
    }
}
