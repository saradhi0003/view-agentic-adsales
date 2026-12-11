@IsTest
private class ViewRateCardLookupTest {
    @IsTest
    static void returnsListAndFloorFromTheNamedPriceBook() {
        Id standardPricebookId = Test.getStandardPricebookId();
        Product2 product = new Product2(Name = 'CTV Impressions (CPM)', ProductCode = 'ADS_CTV_Impressions', IsActive = true);
        insert product;
        insert new PricebookEntry(
            Pricebook2Id = standardPricebookId,
            Product2Id = product.Id,
            UnitPrice = 42,
            IsActive = true
        );
        Pricebook2 card = new Pricebook2(Name = ViewRateCardLookup.PRICEBOOK_NAME, IsActive = true);
        insert card;
        insert new PricebookEntry(
            Pricebook2Id = card.Id,
            Product2Id = product.Id,
            UnitPrice = 42,
            IsActive = true,
            Floor_Price__c = 33.60
        );

        ViewRateCardLookup.Request request = new ViewRateCardLookup.Request();
        request.productCode = 'ADS_CTV_Impressions';
        ViewRateCardLookup.Result result = ViewRateCardLookup.lookupRates(
            new List<ViewRateCardLookup.Request>{ request }
        )[0];
        System.assertEquals(true, result.found);
        System.assertEquals(Decimal.valueOf('42.00'), result.listUnitPrice.setScale(2));
        System.assertEquals(Decimal.valueOf('33.60'), result.floorUnitPrice.setScale(2));
        System.assertEquals(ViewRateCardLookup.PRICEBOOK_NAME, result.pricebookName);
    }

    @IsTest
    static void missingProductIsNotFound() {
        ViewRateCardLookup.Request request = new ViewRateCardLookup.Request();
        request.productCode = 'ADS_DOES_NOT_EXIST';
        ViewRateCardLookup.Result result = ViewRateCardLookup.lookupRates(
            new List<ViewRateCardLookup.Request>{ request }
        )[0];
        System.assertEquals(false, result.found);
        System.assertEquals(null, result.listUnitPrice);
    }
}
