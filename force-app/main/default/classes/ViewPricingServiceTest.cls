@IsTest
private class ViewPricingServiceTest {
    @IsTest
    static void decisionTableMatchesTheMcpGuardrails() {
        assertLine(0, 'accept', 42.00, null);
        assertLine(10, 'accept', 37.80, null);
        assertLine(14.99, 'accept', 35.70, null);
        assertLine(15, 'escalate', 35.70, 'discount_threshold');
        assertLine(20, 'escalate', 33.60, 'discount_threshold');
        assertLine(20.01, 'escalate', 33.60, 'discount_threshold');
        assertLine(21, 'reject', 33.18, 'below_floor');
        assertLine(25, 'reject', 31.50, 'below_floor');
    }

    @IsTest
    static void customFloorRejectsAShallowDiscount() {
        ViewPricingService.LineRequest request = baseRequest();
        request.floorUnitPrice = 40;
        request.discountPct = 10;
        ViewPricingService.LineResult result = ViewPricingService.priceOne(request);
        System.assertEquals('reject', result.decision);
        System.assertEquals(false, result.bookable);
        System.assert(result.guardrailHits.contains('below_floor'));
    }

    @IsTest
    static void missingFloorDefaultsAndStillPrices() {
        ViewPricingService.LineRequest request = baseRequest();
        request.floorUnitPrice = null;
        request.discountPct = 10;
        ViewPricingService.LineResult result = ViewPricingService.priceOne(request);
        System.assertEquals('accept', result.decision);
        System.assertEquals(true, result.bookable);
        System.assert(result.guardrailHits.contains('floor_defaulted'));
        System.assertEquals(37.80, result.netUnitPrice);
    }

    @IsTest
    static void invalidInputIsRejected() {
        ViewPricingService.LineRequest request = baseRequest();
        request.quantity = 0;
        System.assertEquals('reject', ViewPricingService.priceOne(request).decision);
        request = baseRequest();
        request.discountPct = -1;
        System.assertEquals('invalid_input', ViewPricingService.priceOne(request).guardrailHits);
    }

    @IsTest
    static void bulkCallReturnsOneResultPerRequest() {
        ViewPricingService.LineRequest first = baseRequest();
        first.discountPct = 10;
        ViewPricingService.LineRequest second = baseRequest();
        second.discountPct = 25;
        List<ViewPricingService.LineResult> results = ViewPricingService.priceLines(
            new List<ViewPricingService.LineRequest>{ first, second }
        );
        System.assertEquals(2, results.size());
        System.assertEquals('accept', results[0].decision);
        System.assertEquals('reject', results[1].decision);
        System.assertEquals(false, results[1].bookable);
    }

    private static void assertLine(Decimal discount, String decision, Decimal netUnit, String hit) {
        ViewPricingService.LineRequest request = baseRequest();
        request.discountPct = discount;
        ViewPricingService.LineResult result = ViewPricingService.priceOne(request);
        System.assertEquals(decision, result.decision, 'discount ' + discount);
        System.assertEquals(netUnit, result.netUnitPrice, 'net for ' + discount);
        System.assertEquals(netUnit * 1000, result.netTotal);
        System.assertEquals(decision == 'accept', result.bookable);
        System.assertEquals(decision == 'escalate', result.humanRequired);
        if (hit == null) {
            System.assertEquals('', result.guardrailHits);
        } else {
            System.assert(result.guardrailHits.contains(hit));
        }
    }

    private static ViewPricingService.LineRequest baseRequest() {
        ViewPricingService.LineRequest request = new ViewPricingService.LineRequest();
        request.productCode = 'ADS_CTV_Impressions';
        request.listUnitPrice = 42;
        request.floorUnitPrice = 33.60;
        request.quantity = 1000;
        request.discountPct = 0;
        return request;
    }
    @IsTest
    static void rateCardOfferAndProposalTotalsComeFromApex() {
        ViewPricingService.LineRequest offer = new ViewPricingService.LineRequest();
        offer.productCode = 'ADS_CTV_Impressions';
        offer.impressions = 2000000;
        offer.offeredUnitPrice = 36.12;
        ViewPricingService.LineRequest ctv = new ViewPricingService.LineRequest();
        ctv.productCode = 'CTV';
        ctv.quantity = 1000;
        ViewPricingService.LineRequest takeover = new ViewPricingService.LineRequest();
        takeover.productCode = 'Homepage Takeover';
        takeover.quantity = 3;
        takeover.priorLinesTotal = 42000;
        List<ViewPricingService.LineResult> res = ViewPricingService.priceLines(
            new List<ViewPricingService.LineRequest>{ offer, ctv, takeover }
        );
        System.assertEquals('accept', res[0].decision);
        System.assertEquals(36.12, res[0].netUnitPrice);
        System.assertEquals(72240, res[0].lineTotal);
        System.assertEquals(42000, res[1].lineTotal);
        System.assertEquals(30000, res[2].lineTotal);
        System.assertEquals(72000, res[2].grandTotal);
    }
}
