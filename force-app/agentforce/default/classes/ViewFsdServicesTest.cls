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