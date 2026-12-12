@IsTest
private class ViewGetRateCardTest {
    static ViewGetRateCard.Result run(String code, Decimal qty) {
        ViewGetRateCard.Request r = new ViewGetRateCard.Request();
        r.productCode = code;
        r.quantity = qty;
        return ViewGetRateCard.getRates(new List<ViewGetRateCard.Request>{ r })[0];
    }

    @IsTest
    static void homepageNamesAndTierCodesResolve() {
        for (String code : new List<String>{ 'ADS_Homepage_Takeover', 'Homepage Takeover', 'ADS_Homepage_Takeover_T2', 'homepage takeover' }) {
            ViewGetRateCard.Result r = run(code, 3);
            System.assertEquals(true, r.found, code);
            System.assertEquals(10000, r.listUnitPrice, code);
            System.assertEquals(30000, r.listTotal, code);
        }
        System.assertEquals(12000, run('ADS_Homepage_Takeover', 2).listUnitPrice);
        System.assertEquals(8000, run('ADS_Homepage_Takeover', 7).listUnitPrice);
    }

    @IsTest
    static void ctvResolves() {
        ViewGetRateCard.Result r = run('CTV', 1000);
        System.assertEquals(true, r.found);
        System.assertEquals(42, r.listUnitPrice);
        System.assertEquals(42000, r.listTotal);
        System.assertEquals(false, run('NO_SUCH_PRODUCT_XYZ', 1).found);
    }
}
