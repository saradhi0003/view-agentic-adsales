@IsTest
private class ViewPacingServiceTest {
    @IsTest
    static void halfwayThroughAFlightIsBehindWhenDeliveryLags() {
        Flight__c flight = new Flight__c(
            View_Key__c = 'FLTEST',
            Product_Code__c = 'ADS_CTV_Impressions',
            Start_Date__c = Date.newInstance(2026, 1, 1),
            End_Date__c = Date.newInstance(2026, 1, 10),
            Goal_Impressions__c = 1000,
            Net_CPM__c = 36.12
        );
        insert flight;
        insert new Delivery_Daily__c(
            View_Key__c = 'FLTEST-2026-01-01',
            Flight__c = flight.Id,
            Delivery_Date__c = DateTime.newInstanceGmt(2026, 1, 1, 0, 0, 0),
            Impressions__c = 400,
            Spend__c = 14.45
        );
        ViewPacingService.Request request = new ViewPacingService.Request();
        request.flightKey = 'FLTEST';
        request.asOfDate = Date.newInstance(2026, 1, 5);
        ViewPacingService.Result result = ViewPacingService.pace(new List<ViewPacingService.Request>{ request })[0];
        System.assertEquals(true, result.found);
        System.assertEquals(10, result.daysTotal);
        System.assertEquals(5, result.daysElapsed);
        System.assertEquals(400, result.deliveredImpressions);
        System.assertEquals(Decimal.valueOf('500'), result.expectedImpressions);
        System.assertEquals(Decimal.valueOf('0.8000'), result.paceIndex);
        System.assertEquals('behind', result.paceLabel);
    }

    @IsTest
    static void unknownFlightIsNotFound() {
        ViewPacingService.Request request = new ViewPacingService.Request();
        request.flightKey = 'FL-MISSING';
        request.asOfDate = Date.newInstance(2026, 1, 5);
        ViewPacingService.Result result = ViewPacingService.pace(new List<ViewPacingService.Request>{ request })[0];
        System.assertEquals(false, result.found);
        System.assertEquals('not_started', result.paceLabel);
    }
}
