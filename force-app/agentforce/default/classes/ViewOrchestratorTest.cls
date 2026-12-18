/**
 * ViewOrchestrator: the deterministic fan-out. The first test is smoke test 1 from
 * specs/P2-orchestrator-escalation.md, which must reach both Delivery & Pacing and Billing.
 */
@IsTest
private class ViewOrchestratorTest {
    @IsTest
    static void pacingAndBillingQuestionReachesBothSpecialists() {
        ViewOrchestrator.Req r = new ViewOrchestrator.Req();
        r.question = 'How is Crestline CTV flight pacing and is its last invoice paid?';
        r.scopeMode = 'seller';
        r.accountKey = 'Crestline';
        ViewOrchestrator.Res res = ViewOrchestrator.one(r);

        System.assertEquals(true, res.routed);
        System.assert(res.specialists.contains('Delivery & Pacing'), res.specialists);
        System.assert(res.specialists.contains('Billing & Reconciliation'), res.specialists);
        System.assert(res.actions.contains('view_ops_pacing'), res.actions);
        System.assert(res.actions.contains('view_ops_billing'), res.actions);
        System.assertEquals(false, res.needsMoneyActions, 'no price is being asked for');
        System.assertEquals('none', res.missingInputs, 'pacing uses active CTV/Display default scope; no lineKey required');
        System.assert(res.sourcesLine.startsWith('Sources: '));
        System.assert(res.plan.contains('ONE answer'), res.plan);
        System.assert(res.rationale.contains('combined answer'));
        System.assertEquals('p2o-showcase-1', res.routeVersion);
    }

    @IsTest
    static void moneyQuestionNamesTheFixedMoneyActionsOnly() {
        ViewOrchestrator.Req r = new ViewOrchestrator.Req();
        r.question = 'What CPM should we quote for 2M CTV impressions, and what is the discount off list?';
        r.scopeMode = 'seller';
        ViewOrchestrator.Res res = ViewOrchestrator.one(r);

        System.assertEquals(true, res.needsMoneyActions);
        System.assertEquals('get_rate_card, price_lines', res.moneyActions);
        System.assert(res.specialists.contains('Deal Desk & Proposal'), res.specialists);
        System.assert(res.plan.contains('get_rate_card, price_lines'), res.plan);
        System.assert(res.plan.contains('No specialist action may produce a price'), res.plan);
    }

    @IsTest
    static void buyerScopeIsRefusedAndSentToTheBuyerDesk() {
        ViewOrchestrator.Req r = new ViewOrchestrator.Req();
        r.question = 'Can you do CTV at $20 CPM?';
        r.scopeMode = 'buyer';
        ViewOrchestrator.Res res = ViewOrchestrator.one(r);

        System.assertEquals(false, res.routed);
        System.assertEquals('none', res.specialists);
        System.assertEquals('none', res.actions);
        System.assert(res.plan.contains('Stop'));
        System.assert(res.rationale.contains('View Buyer Desk'), res.rationale);
    }

    @IsTest
    static void everySpecialistCanBeReachedWhenTheKeysAreSupplied() {
        ViewOrchestrator.Req r = new ViewOrchestrator.Req();
        r.question =
            'Executive brief: flight pacing, creative spec, political disclosure, segment consent, partner settlement, ' +
            'invoice payment, forecast quota, avails yield, renewal upsell and the proposal price.';
        r.scopeMode = 'manager';
        r.accountKey = 'A007';
        r.lineKey = 'F0101';
        r.orderKey = 'IO0007';
        r.segmentId = 'SEG012';
        r.partnerKey = 'A045';
        r.repKey = 'U012';
        r.invoiceKey = 'INV0101';
        List<ViewOrchestrator.Res> batch = ViewOrchestrator.route(new List<ViewOrchestrator.Req>{ r });
        ViewOrchestrator.Res res = batch[0];

        System.assertEquals(1, batch.size());
        for (String specialist : new List<String>{
            'Delivery & Pacing',
            'Ad Ops & Creative QA',
            'Political & Compliance',
            'Audience & Privacy',
            'Partner Share',
            'Billing & Reconciliation',
            'RevOps Forecast',
            'Executive Brief',
            'Deal Desk & Proposal',
            'Account Growth',
            'Yield & Inventory'
        }) {
            System.assert(res.specialists.contains(specialist), specialist + ' missing from ' + res.specialists);
        }
        System.assert(res.missingInputs.contains('productCode'), 'money inputs still have to come from the turn');
        System.assert(res.plan.contains('1)') && res.plan.contains('11)'), res.plan);
    }

    @IsTest
    static void unmatchedQuestionFallsBackToTheSemanticLayer() {
        ViewOrchestrator.Req r = new ViewOrchestrator.Req();
        r.question = 'Who should I talk to about the holiday party?';
        r.scopeMode = 'csm';
        ViewOrchestrator.Res res = ViewOrchestrator.one(r);

        System.assertEquals(true, res.routed);
        System.assertEquals('Data & Policy', res.specialists);
        System.assertEquals('answer_with_data', res.actions);
        System.assertEquals('none', res.missingInputs);
        System.assert(res.rationale.contains('No specialist keyword matched'));
    }

    @IsTest
    static void blankQuestionAndNullRequest() {
        ViewOrchestrator.Req blank = new ViewOrchestrator.Req();
        blank.scopeMode = 'seller';
        ViewOrchestrator.Res res = ViewOrchestrator.one(blank);
        System.assertEquals(false, res.routed);
        System.assertEquals('none', res.specialists);
        System.assert(res.plan.contains('Ask the employee'));

        ViewOrchestrator.Res nullReq = ViewOrchestrator.one(null);
        System.assertEquals(false, nullReq.routed);
        System.assertEquals('Sources: none', nullReq.sourcesLine);
    }
}
