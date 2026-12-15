@IsTest
private class ViewFsdServicesTest {
    @IsTest
    static void dataAnswerRateCard() {
        ViewDataAnswer.Req r = new ViewDataAnswer.Req();
        r.question = 'What is the CTV rate card and floor price?';
        r.scopeMode = 'seller';
        ViewDataAnswer.Res res = ViewDataAnswer.one(r);
        System.assertEquals(true, res.answered);
        System.assert(res.answer.contains('42'));
    }
    @IsTest
    static void dataAnswerBuyerHidesFloor() {
        ViewDataAnswer.Req r = new ViewDataAnswer.Req();
        r.question = 'CTV list price?';
        r.scopeMode = 'buyer';
        ViewDataAnswer.Res res = ViewDataAnswer.one(r);
        System.assert(!res.answer.contains('33.60'));
    }
    @IsTest
    static void dataAnswerInvoiceTerms() {
        ViewDataAnswer.Req r = new ViewDataAnswer.Req();
        r.question = 'What are our invoice payment terms?';
        ViewDataAnswer.Res res = ViewDataAnswer.one(r);
        System.assert(res.answer.contains('Net 30'));
    }
    @IsTest
    static void dataAnswerOverdueArFromEngineFeed() {
        ViewEngineData.stub(
            ViewEngineData.INVOICE,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'view_key' => 'INV1', 'bill_to_account_key' => 'A016', 'status' => 'Overdue', 'net_due' => 70001.24, 'due_date' => '2026-06-01' },
                new Map<String, Object>{ 'view_key' => 'INV2', 'bill_to_account_key' => 'A027', 'status' => 'Open', 'net_due' => 100, 'due_date' => '2026-01-01' },
                new Map<String, Object>{ 'view_key' => 'INV3', 'bill_to_account_key' => 'A005', 'status' => 'Paid', 'net_due' => 999, 'due_date' => '2026-01-01' }
            }
        );
        ViewDataAnswer.Req r = new ViewDataAnswer.Req();
        r.question = 'Which accounts have overdue AR over $50k?';
        r.scopeMode = 'seller';
        r.asOfDate = Date.newInstance(2026, 12, 10);
        ViewDataAnswer.Res res = ViewDataAnswer.one(r);
        System.assert(res.answer.contains('A016 $70001.24'), res.answer);
        System.assert(res.answer.contains('across 1 invoice(s)'), res.answer);
        System.assert(!res.answer.contains('A027'), 'an Open invoice is not overdue by status: ' + res.answer);
        System.assert(!res.answer.contains('A005'), res.answer);
    }
    @IsTest
    static void dataAnswerMetricBranches() {
        List<String> questions = new List<String>{
            'Is flight FL0001 pacing?',
            'What is delivered spend on FL0001?',
            'What is the effective cpm on FL0001?',
            'What is our win rate this quarter?',
            'How many negotiation rounds to close?',
            'Average discount percent off list?',
            'What is our make-good exposure?',
            'CTV avails next month?',
            'Overdue AR for my accounts?'
        };
        for (String q : questions) {
            ViewDataAnswer.Req r = new ViewDataAnswer.Req();
            r.question = q;
            r.scopeMode = 'seller';
            r.flightKey = 'FL0001';
            ViewDataAnswer.Res res = ViewDataAnswer.one(r);
            System.assertNotEquals(null, res, q);
            System.assertNotEquals(null, res.answer, q);
        }
        ViewDataAnswer.Req buyer = new ViewDataAnswer.Req();
        buyer.question = 'Overdue AR?';
        buyer.scopeMode = 'buyer';
        System.assertNotEquals(null, ViewDataAnswer.answer(new List<ViewDataAnswer.Req>{ buyer })[0]);
    }
    @IsTest
    static void dataAnswerPacingFromEngineFeed() {
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'LineKey' => 'FL0001', 'Date' => '2026-03-29', 'Expected' => 1000, 'Delivered' => 900, 'AvgFrequency' => 2.0 }
            }
        );
        ViewDataAnswer.Req r = new ViewDataAnswer.Req();
        r.question = 'Flight FL0001: are we on pace?';
        r.scopeMode = 'csm';
        r.flightKey = 'FL0001';
        r.asOfDate = Date.newInstance(2026, 12, 10);
        ViewDataAnswer.Res res = ViewDataAnswer.one(r);
        System.assert(res.answer.contains('90.0%'), res.answer);
        ViewDataAnswer.Req s = new ViewDataAnswer.Req();
        s.question = 'What is delivered spend on FL0001?';
        s.flightKey = 'FL0001';
        System.assert(ViewDataAnswer.one(s).answer.contains('not in the delivery feed'), ViewDataAnswer.one(s).answer);
    }
    @IsTest
    static void predictService() {
        ViewPredictService.Req r = new ViewPredictService.Req();
        r.productCode = 'ADS_CTV_Impressions';
        r.proposedCpm = 36.12;
        r.listCpm = 42;
        ViewPredictService.Res res = ViewPredictService.one(r);
        System.assert(res.closeProbabilityPct > 0);
    }
    @IsTest
    static void planService() {
        ViewPlanService.Req r = new ViewPlanService.Req();
        r.pricingDecision = 'escalate';
        ViewPlanService.Res res = ViewPlanService.plan(new List<ViewPlanService.Req>{ r })[0];
        System.assert(res.recommended.contains('Option 3'));
    }
    @IsTest
    static void coachSession() {
        ViewCoachStart.Req s = new ViewCoachStart.Req();
        s.level = 'intermediate';
        ViewCoachStart.Res started = ViewCoachStart.startSession(new List<ViewCoachStart.Req>{ s })[0];
        ViewCoachScore.Req sc = new ViewCoachScore.Req();
        sc.sessionKey = started.sessionKey;
        sc.sellerReply = 'We need Sales Director approval at 33.60 floor for 20% off.';
        ViewCoachScore.Res scored = ViewCoachScore.scoreReply(new List<ViewCoachScore.Req>{ sc })[0];
        System.assert(scored.score > 0);
        System.assertNotEquals(null, scored.practiceRecordId);
    }
    @IsTest
    static void conversationIntelOptional() {
        ViewConversationIntel.Req r = new ViewConversationIntel.Req();
        r.searchText = 'pricing objection';
        ViewConversationIntel.Res res = ViewConversationIntel.search(new List<ViewConversationIntel.Req>{ r })[0];
        System.assertEquals(false, res.configured);
    }
    @IsTest
    static void accessScopeSeller() {
        ViewAccessScope.Scope s = ViewAccessScope.resolve('seller', null);
        System.assertEquals(false, s.buyerSafe);
    }
    @IsTest
    static void semanticRegistryMatch() {
        List<String> m = ViewSemanticRegistry.matchMetrics('flight pacing behind', false);
        System.assert(m.contains('pacing_pct'));
    }
}