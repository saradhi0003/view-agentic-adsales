@IsTest
private class ViewSellerPlaybookTest {
    @IsTest static void contextNotFoundDegrades() {
        ViewSellerContext.Req r = new ViewSellerContext.Req();
        r.accountKey = 'No Such Account';
        List<ViewSellerContext.Res> out = ViewSellerContext.getContext(new List<ViewSellerContext.Req>{ r });
        System.assertEquals(1, out.size());
    }
    @IsTest static void notifyCreatesTask() {
        ViewSellerRoundNotice.Req r = new ViewSellerRoundNotice.Req();
        r.accountName = 'Acme'; r.ownerEmail = UserInfo.getUserEmail(); r.roundSummary = 'Round 1: buyer 20.00, rejected below floor';
        List<ViewSellerRoundNotice.Res> out = ViewSellerRoundNotice.notifySeller(new List<ViewSellerRoundNotice.Req>{ r });
        System.assertNotEquals(null, out[0].taskId);
    }
    @IsTest static void weeklyJob() {
        insert new List<Agent_Run_Log__c>{
            new Agent_Run_Log__c(Topic__c = 'Negotiation', Outcome__c = 'escalated', Input__c = 'Acme 33.60', View_Key__c = 'T1'),
            new Agent_Run_Log__c(Topic__c = 'Negotiation', Outcome__c = 'accepted', Input__c = 'Acme 36.12', View_Key__c = 'T2')
        };
        Test.startTest();
        System.assertEquals(2, ViewWeeklyLearning.run());
        System.schedule('t', '0 0 6 ? * MON', new ViewWeeklyLearning());
        Test.stopTest();
    }
    @IsTest static void walkAwayFloorIsStricter() {
        ViewPricingService.LineRequest q = new ViewPricingService.LineRequest();
        q.listUnitPrice = 42; q.floorUnitPrice = 33.60; q.walkAwayCpm = 35.00; q.quantity = 2000; q.discountPct = 18; q.productCode = 'ADS_CTV_Impressions';
        ViewPricingService.LineResult res = ViewPricingService.priceOne(q);
        System.assertEquals(false, res.bookable);
    }
}
