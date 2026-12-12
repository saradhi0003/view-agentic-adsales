@IsTest
private class ViewBuyerQuoteTest {
    static String ALLOWED = '001000000000001AAA|Bluepeak Media;001000000000002AAA|Bluepeak Social';
    static String ASK = 'Bluepeak Media';

    static ViewBuyerQuote.Result run(String code, Decimal impressions, Decimal qty, Decimal offer) {
        ViewBuyerQuote.Request r = new ViewBuyerQuote.Request();
        r.productCode = code;
        r.impressions = impressions;
        r.quantity = qty;
        r.offeredUnitPrice = offer;
        r.allowedAccounts = ALLOWED;
        r.accountRequest = ASK;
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
    @IsTest
    static void scopingRefusesOtherAccountsAndAsksWhichClient() {
        ASK = 'Crestline Bank';
        System.assertEquals('refused', run('CTV', 2000000, null, 36).decision);
        ASK = null;
        System.assertEquals('need_account', run('CTV', 2000000, null, 36).decision);
        ASK = 'social';
        ViewBuyerQuote.Result ok = run('CTV', 2000000, null, 36);
        System.assertEquals('accept', ok.decision);
        System.assertEquals('001000000000002AAA', ok.accountId);
        ALLOWED = null;
        ASK = 'Bluepeak Media';
        System.assertEquals('refused', run('CTV', 2000000, null, 36).decision);
        ALLOWED = '001000000000009AAA|Solo Co';
        ASK = null;
        System.assertEquals('accept', run('CTV', 2000000, null, 36).decision);
        ASK = 'Bluepeak Media';
        System.assertEquals('refused', run('CTV', 2000000, null, 36).decision);
    }
}
