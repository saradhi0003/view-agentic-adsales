/**
 * Reads list and floor price from the named rate card.
 * The price book name uses an en dash, matching the sample price book.
 */
public with sharing class ViewRateCardLookup {
    public static final String PRICEBOOK_NAME = 'AdSales Rate Card – Always-On 2026';

    public class Request {
        @InvocableVariable(required=true label='Product code')
        public String productCode;
    }

    public class Result {
        @InvocableVariable
        public String productCode;
        @InvocableVariable
        public Decimal listUnitPrice;
        @InvocableVariable
        public Decimal floorUnitPrice;
        @InvocableVariable
        public Boolean found;
        @InvocableVariable
        public String pricebookName;
    }

    @InvocableMethod(
        label='View Get Rate Card'
        description='Reads list and floor unit price for a product on the AdSales rate card.'
        category='View'
    )
    public static List<Result> lookupRates(List<Request> requests) {
        Set<String> codes = new Set<String>();
        for (Request request : requests) {
            if (request.productCode != null) {
                codes.add(request.productCode);
            }
        }
        Map<String, PricebookEntry> byCode = new Map<String, PricebookEntry>();
        if (!codes.isEmpty()) {
            for (PricebookEntry entry : [
                SELECT UnitPrice, Floor_Price__c, Product2.ProductCode
                FROM PricebookEntry
                WHERE IsActive = true AND Pricebook2.Name = :PRICEBOOK_NAME AND Product2.ProductCode IN :codes
            ]) {
                byCode.put(entry.Product2.ProductCode, entry);
            }
        }
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            results.add(toResult(request, byCode.get(request.productCode)));
        }
        return results;
    }

    private static Result toResult(Request request, PricebookEntry entry) {
        Result out = new Result();
        out.productCode = request.productCode;
        out.pricebookName = PRICEBOOK_NAME;
        out.found = entry != null;
        if (entry == null) {
            return out;
        }
        out.listUnitPrice = entry.UnitPrice;
        if (entry.Floor_Price__c == null) {
            out.floorUnitPrice = (entry.UnitPrice * 0.8).setScale(2, RoundingMode.HALF_UP);
        } else {
            out.floorUnitPrice = entry.Floor_Price__c;
        }
        return out;
    }
}
