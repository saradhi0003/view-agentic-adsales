/**
 * Floor and discount rules for one quote line.
 * Half-up to the cent, then compare to the floor. A bookable result is never below the floor.
 * Discount at or above 15 percent of list escalates to a person.
 * The same table is covered by mcp/tests/test_guardrails.py.
 */
public with sharing class ViewPricingService {
    public static final Decimal ESCALATE_DISCOUNT_PCT = 15;

    public class LineRequest {
        @InvocableVariable(required=true label='List unit price')
        public Decimal listUnitPrice;
        @InvocableVariable(required=false label='Floor unit price')
        public Decimal floorUnitPrice;
        @InvocableVariable(required=true label='Quantity')
        public Decimal quantity;
        @InvocableVariable(required=false label='Discount percent')
        public Decimal discountPct;
        @InvocableVariable(required=false label='Product code')
        public String productCode;
        @InvocableVariable(required=false label='Playbook walk-away CPM' description='Seller playbook walk-away price. Can only raise the floor, never lower it.')
        public Decimal walkAwayCpm;
        @InvocableVariable(required=false label='Offered unit price' description='Buyer offer or agreed unit price. When set, it is priced directly instead of discount percent.')
        public Decimal offeredUnitPrice;
        @InvocableVariable(required=false label='Quantity in impressions' description='For CPM products, impressions; converted to thousands when quantity is not given.')
        public Decimal impressions;
        @InvocableVariable(required=false label='Prior lines total' description='Sum of net totals of earlier lines in the same proposal, added into grandTotal.')
        public Decimal priorLinesTotal;
    }

    public class LineResult {
        @InvocableVariable
        public String productCode;
        @InvocableVariable
        public Decimal netUnitPrice;
        @InvocableVariable
        public Decimal netTotal;
        @InvocableVariable(label='Line total')
        public Decimal lineTotal;
        @InvocableVariable(label='Grand total' description='Line total plus prior lines total.')
        public Decimal grandTotal;
        @InvocableVariable
        public Decimal listUnitPrice;
        @InvocableVariable
        public Decimal floorUnitPrice;
        @InvocableVariable
        public Boolean rateFound;
        @InvocableVariable
        public String decision;
        @InvocableVariable
        public String guardrailHits;
        @InvocableVariable
        public Boolean bookable;
        @InvocableVariable
        public Boolean humanRequired;
    }

    @InvocableMethod(
        label='View Price Lines'
        description='Applies the floor CPM and the 15 percent discount rule. Never returns a bookable price below the floor.'
        category='View'
    )
    public static List<LineResult> priceLines(List<LineRequest> requests) {
        List<View_Rate_Card__mdt> rows = [
            SELECT Product_Code__c, Product_Name__c, Min_Quantity__c, Max_Quantity__c, List_Price__c, Floor_Price__c, Unit_Label__c
            FROM View_Rate_Card__mdt
        ];
        List<LineResult> results = new List<LineResult>();
        Decimal running = 0;
        for (LineRequest request : requests) {
            LineResult r = priceOne(resolve(request, rows));
            Decimal prior = request.priorLinesTotal == null ? running : request.priorLinesTotal;
            r.grandTotal = ((r.netTotal == null ? 0 : r.netTotal) + prior).setScale(2, RoundingMode.HALF_UP);
            running += r.netTotal == null ? 0 : r.netTotal;
            results.add(r);
        }
        return results;
    }

    /** Fill list/floor from the rate card when a product code is given, and convert impressions to CPM units. */
    public static LineRequest resolve(LineRequest request, List<View_Rate_Card__mdt> rows) {
        LineRequest q = request.clone();
        if (String.isBlank(q.productCode)) return q;
        Decimal qty = q.quantity;
        if (q.impressions != null && q.impressions > 0) qty = q.impressions / 1000;
        ViewGetRateCard.Result rc = ViewGetRateCard.lookup(rows, q.productCode, qty);
        if (rc.found) {
            q.productCode = rc.productCode;
            q.listUnitPrice = rc.listUnitPrice;
            q.floorUnitPrice = rc.floorUnitPrice;
            Boolean perThousand = rc.unitLabel != null && rc.unitLabel.contains('1,000');
            if (perThousand && q.impressions != null && q.impressions > 0) {
                q.quantity = q.impressions / 1000;
            } else if (perThousand && q.quantity != null && q.quantity >= 100000 && Math.mod((Long) q.quantity, 1000) == 0) {
                // Model passed raw impressions instead of CPM units.
                q.quantity = q.quantity / 1000;
            }
        }
        return q;
    }

    public static LineResult priceOne(LineRequest request) {
        LineResult out = new LineResult();
        out.productCode = request.productCode;
        out.bookable = false;
        out.humanRequired = false;
        List<String> hits = new List<String>();
        if (request.listUnitPrice == null || request.quantity == null || request.quantity <= 0 || request.listUnitPrice < 0) {
            out.decision = 'reject';
            hits.add('invalid_input');
            out.guardrailHits = String.join(hits, ',');
            out.netUnitPrice = 0;
            out.netTotal = 0;
            return out;
        }
        if (request.discountPct != null && request.discountPct < 0) {
            out.decision = 'reject';
            hits.add('invalid_input');
            out.guardrailHits = String.join(hits, ',');
            out.netUnitPrice = 0;
            out.netTotal = 0;
            return out;
        }
        Decimal discount = request.discountPct == null ? 0 : request.discountPct;
        if (request.offeredUnitPrice != null && request.offeredUnitPrice > 0 && request.listUnitPrice > 0) {
            discount = ((request.listUnitPrice - request.offeredUnitPrice) / request.listUnitPrice * 100).setScale(4, RoundingMode.HALF_UP);
        }
        Decimal floor = request.floorUnitPrice;
        if (floor == null) {
            floor = (request.listUnitPrice * 0.8).setScale(2, RoundingMode.HALF_UP);
            hits.add('floor_defaulted');
        }
        if (request.walkAwayCpm != null && request.walkAwayCpm > floor) {
            floor = request.walkAwayCpm;
            hits.add('playbook_floor');
        }
        Decimal factor = (100 - discount) / 100;
        Decimal netUnit = (request.offeredUnitPrice != null && request.offeredUnitPrice > 0)
            ? request.offeredUnitPrice.setScale(2, RoundingMode.HALF_UP)
            : (request.listUnitPrice * factor).setScale(2, RoundingMode.HALF_UP);
        out.netUnitPrice = netUnit;
        out.netTotal = (netUnit * request.quantity).setScale(2, RoundingMode.HALF_UP);
        out.lineTotal = out.netTotal;
        out.grandTotal = out.netTotal;
        out.listUnitPrice = request.listUnitPrice;
        out.floorUnitPrice = floor;
        if (netUnit < floor) {
            out.decision = 'reject';
            hits.add('below_floor');
        } else if (discount >= ESCALATE_DISCOUNT_PCT) {
            out.decision = 'escalate';
            hits.add('discount_threshold');
            out.humanRequired = true;
        } else {
            out.decision = 'accept';
            out.bookable = true;
        }
        out.guardrailHits = String.join(hits, ',');
        return out;
    }
}
