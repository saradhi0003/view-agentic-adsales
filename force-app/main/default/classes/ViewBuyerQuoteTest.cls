@IsTest
private class ViewBuyerQuoteTest {
    static ViewBuyerQuote.Result run(String code, Decimal impressions, Decimal qty, Decimal offer) {
        ViewBuyerQuote.Request r = new ViewBuyerQuote.Request();
        r.productCode = code;
        r.impressions = impressions;
        r.quantity = qty;
        r.offeredUnitPrice = offer;
        return ViewBuyerQuote.quote(new List<ViewBuyerQuote.Request>{ r })[0];
    }

    @IsTest
    static void ctvQuoteAcceptCounterAndApproval() {
        ViewBuyerQuote.Result q = run('CTV', 2000000, null, null);
        System.assertEquals('quote', q.decision);
        System.assertEquals(84000, q.lineTotal);
        ViewBuyerQuote.Result a = run('CTV', 2000000, null, 36);
        System.assertEquals('accept', a.decision);
        System.assertEquals(72000, a.lineTotal);
        ViewBuyerQuote.Result c = run('CTV', 2000000, null, 30);
        System.assertEquals('counter', c.decision);
        System.assertEquals(33.60, c.counterUnitPrice);
        System.assertEquals(67200, c.counterTotal);
        System.assert(!c.buyerMessage.toLowerCase().contains('floor'));
        ViewBuyerQuote.Result e = run('CTV', 2000000, null, 34);
        System.assertEquals('needs_approval', e.decision);
        System.assertEquals(36.12, e.counterUnitPrice);
    }

    @IsTest
    static void takeoverIsPerDay() {
        ViewBuyerQuote.Result t = run('Homepage Takeover', null, 3, null);
        System.assertEquals(10000, t.listUnitPrice);
        System.assertEquals(30000, t.lineTotal);
        System.assertEquals('not_found', run('NOPE_XYZ', null, 1, null).decision);
    }
}
