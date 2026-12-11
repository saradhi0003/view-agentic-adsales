/**
 * Delivered impressions versus the straight-line goal through an as-of date.
 * Same formula as the MCP get_pacing tool: elapsed days over flight days.
 */
public with sharing class ViewPacingService {
    public class Request {
        @InvocableVariable(required=true label='Flight key')
        public String flightKey;
        @InvocableVariable(required=false label='As-of date')
        public Date asOfDate;
    }

    public class Result {
        @InvocableVariable
        public String flightKey;
        @InvocableVariable
        public Boolean found;
        @InvocableVariable
        public Integer goalImpressions;
        @InvocableVariable
        public Integer deliveredImpressions;
        @InvocableVariable
        public Decimal deliveredSpend;
        @InvocableVariable
        public Integer daysTotal;
        @InvocableVariable
        public Integer daysElapsed;
        @InvocableVariable
        public Decimal expectedImpressions;
        @InvocableVariable
        public Decimal paceIndex;
        @InvocableVariable
        public String paceLabel;
    }

    @InvocableMethod(
        label='View Get Pacing'
        description='Compares delivered impressions on a flight with the straight-line goal.'
        category='View'
    )
    public static List<Result> pace(List<Request> requests) {
        Set<String> keys = new Set<String>();
        for (Request request : requests) {
            keys.add(request.flightKey);
        }
        Map<String, Flight__c> flights = new Map<String, Flight__c>();
        for (Flight__c flight : [
            SELECT Id, View_Key__c, Goal_Impressions__c, Start_Date__c, End_Date__c
            FROM Flight__c
            WHERE View_Key__c IN :keys
        ]) {
            flights.put(flight.View_Key__c, flight);
        }
        Map<Id, AggregateResult> totals = new Map<Id, AggregateResult>();
        if (!flights.isEmpty()) {
            Set<Id> flightIds = new Set<Id>();
            for (Flight__c flight : flights.values()) {
                flightIds.add(flight.Id);
            }
            for (AggregateResult aggregate : [
                SELECT Flight__c flightId, SUM(Impressions__c) impressions, SUM(Spend__c) spend
                FROM Delivery_Daily__c
                WHERE Flight__c IN :flightIds
                GROUP BY Flight__c
            ]) {
                totals.put((Id) aggregate.get('flightId'), aggregate);
            }
        }
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            results.add(toResult(request, flights.get(request.flightKey), totals));
        }
        return results;
    }

    private static Result toResult(Request request, Flight__c flight, Map<Id, AggregateResult> totals) {
        Result out = new Result();
        out.flightKey = request.flightKey;
        out.found = flight != null;
        out.deliveredImpressions = 0;
        out.deliveredSpend = 0;
        if (flight == null || flight.Start_Date__c == null || flight.End_Date__c == null) {
            out.paceLabel = 'not_started';
            return out;
        }
        out.goalImpressions = flight.Goal_Impressions__c == null ? 0 : flight.Goal_Impressions__c.intValue();
        AggregateResult aggregate = totals.get(flight.Id);
        if (aggregate != null) {
            Decimal impressions = (Decimal) aggregate.get('impressions');
            Decimal spend = (Decimal) aggregate.get('spend');
            out.deliveredImpressions = impressions == null ? 0 : impressions.intValue();
            out.deliveredSpend = spend == null ? 0 : spend;
        }
        Date asOf = request.asOfDate == null ? Date.today() : request.asOfDate;
        out.daysTotal = flight.Start_Date__c.daysBetween(flight.End_Date__c) + 1;
        if (asOf < flight.Start_Date__c) {
            out.daysElapsed = 0;
        } else {
            Date capped = asOf > flight.End_Date__c ? flight.End_Date__c : asOf;
            out.daysElapsed = flight.Start_Date__c.daysBetween(capped) + 1;
        }
        if (out.daysElapsed <= 0 || out.daysTotal <= 0 || out.goalImpressions == 0) {
            out.expectedImpressions = 0;
            out.paceLabel = 'not_started';
            return out;
        }
        Decimal expected = (Decimal.valueOf(out.goalImpressions) * Decimal.valueOf(out.daysElapsed)) / Decimal.valueOf(out.daysTotal);
        out.expectedImpressions = expected.setScale(0, RoundingMode.HALF_UP);
        if (expected == 0) {
            out.paceLabel = 'not_started';
            return out;
        }
        Decimal pace = Decimal.valueOf(out.deliveredImpressions) / expected;
        out.paceIndex = pace.setScale(4, RoundingMode.HALF_UP);
        if (pace < 0.90) {
            out.paceLabel = 'behind';
        } else if (pace > 1.10) {
            out.paceLabel = 'ahead';
        } else {
            out.paceLabel = 'on_track';
        }
        return out;
    }
}
