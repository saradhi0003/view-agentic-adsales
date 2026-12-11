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
    }

    public class LineResult {
        @InvocableVariable
        public String productCode;
        @InvocableVariable
        public Decimal netUnitPrice;
        @InvocableVariable
        public Decimal netTotal;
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
        List<LineResult> results = new List<LineResult>();
        for (LineRequest request : requests) {
            results.add(priceOne(request));
        }
        return results;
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
        Decimal netUnit = (request.listUnitPrice * factor).setScale(2, RoundingMode.HALF_UP);
        out.netUnitPrice = netUnit;
        out.netTotal = (netUnit * request.quantity).setScale(2, RoundingMode.HALF_UP);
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
