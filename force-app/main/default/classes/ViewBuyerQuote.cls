/**
 * Buyer-safe pricing for the customer-facing View Buyer Desk agent.
 * Wraps ViewGetRateCard + ViewPricingService (same rules as the seller agent) and never returns
 * floor prices, margins or playbook data. Totals are computed here, never by the model.
 */
public with sharing class ViewBuyerQuote {
    public static final Decimal AUTO_ACCEPT_DISCOUNT_PCT = 14;

    public class Request {
        @InvocableVariable(required=true label='Product code or name' description='e.g. CTV, ADS_CTV_Impressions, Homepage Takeover')
        public String productCode;
        @InvocableVariable(required=false label='Impressions' description='Raw impressions for CPM products, e.g. 2000000')
        public Decimal impressions;
        @InvocableVariable(required=false label='Quantity' description='Days for Homepage Takeover; CPM units only if impressions is not given')
        public Decimal quantity;
        @InvocableVariable(required=false label='Offered unit price' description='Buyer offer (CPM or per-day price). Leave empty for a rate quote.')
        public Decimal offeredUnitPrice;
        @InvocableVariable(required=false label='Prior lines total' description='Sum of earlier lineTotal values in the same proposal')
        public Decimal priorLinesTotal;
        @InvocableVariable(required=false label='Account requested' description='Client or account the buyer names (name or Id). Leave empty unless the buyer names one.')
        public String accountRequest;
        @InvocableVariable(required=false label='Allowed accounts' description='Verified list id|label;id|label. Bound from the verified session, never from the buyer.')
        public String allowedAccounts;
        @InvocableVariable(required=false label='Buyer type' description='advertiser, agency or direct_client. Bound from the verified session.')
        public String buyerType;
    }

    public class Acct {
        public String id;
        public String label;
    }

    public static List<Acct> parseAllowed(String raw) {
        List<Acct> out = new List<Acct>();
        if (String.isBlank(raw)) return out;
        for (String part : raw.split(';')) {
            List<String> p = part.split('\\|');
            if (p.size() >= 1 && String.isNotBlank(p[0])) {
                Acct x = new Acct();
                x.id = p[0].trim();
                x.label = p.size() > 1 ? p[1].trim() : p[0].trim();
                out.add(x);
            }
        }
        return out;
    }

    static String labels(List<Acct> accts) {
        List<String> l = new List<String>();
        for (Acct x : accts) l.add(x.label);
        return String.join(l, ', ');
    }

    /** Returns the one allowed account the buyer means, or null (with decision and message set on res). */
    static Acct resolveAccount(Request q, List<Acct> allowed, Result res) {
        if (allowed.isEmpty()) {
            res.decision = 'refused';
            res.buyerMessage = 'This session is not linked to a verified buyer account, so I cannot quote. Please sign in again.';
            return null;
        }
        String ask = q.accountRequest == null ? '' : q.accountRequest.trim().toLowerCase();
        if (String.isBlank(ask)) {
            if (allowed.size() == 1) return allowed[0];
            res.decision = 'need_account';
            res.buyerMessage = 'Which client is this for? You can act for: ' + labels(allowed) + '.';
            return null;
        }
        List<Acct> hits = new List<Acct>();
        for (Acct x : allowed) {
            String lab = x.label.toLowerCase();
            Boolean idHit = ask.length() >= 15 && x.id.toLowerCase().startsWith(ask.substring(0, 15));
            if (idHit || lab == ask || lab.contains(ask) || ask.contains(lab)) hits.add(x);
        }
        if (hits.size() == 1) return hits[0];
        if (hits.size() > 1) {
            res.decision = 'need_account';
            res.buyerMessage = 'That matches more than one of your accounts. Which one: ' + labels(hits) + '?';
            return null;
        }
        res.decision = 'refused';
        res.buyerMessage = 'I can only quote for accounts on your list (' + labels(allowed) + '). That account is not one of them, so I cannot quote or act for it.';
        return null;
    }

    public class Result {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String productCode;
        @InvocableVariable public String productName;
        @InvocableVariable public String unitLabel;
        @InvocableVariable public Decimal listUnitPrice;
        @InvocableVariable public Decimal quantity;
        @InvocableVariable public Decimal offeredUnitPrice;
        @InvocableVariable(description='quote, accept, counter, needs_approval or not_found')
        public String decision;
        @InvocableVariable(description='Total at list (quote) or at the accepted price') public Decimal lineTotal;
        @InvocableVariable public Decimal grandTotal;
        @InvocableVariable public Decimal counterUnitPrice;
        @InvocableVariable public Decimal counterTotal;
        @InvocableVariable(description='Buyer-safe sentence to relay') public String buyerMessage;
        @InvocableVariable public String accountId;
        @InvocableVariable public String accountLabel;
    }

    @InvocableMethod(label='View Buyer Quote' description='Buyer-safe rate quote or offer response with totals computed in Apex. Never exposes floors.' category='View')
    public static List<Result> quote(List<Request> requests) {
        List<View_Rate_Card__mdt> rows = [
            SELECT Product_Code__c, Product_Name__c, Min_Quantity__c, Max_Quantity__c, List_Price__c, Floor_Price__c, Unit_Label__c
            FROM View_Rate_Card__mdt
        ];
        List<Result> out = new List<Result>();
        for (Request q : requests) {
            out.add(one(q, rows));
        }
        return out;
    }

    static String usd(Decimal v) {
        return '$' + v.setScale(2, RoundingMode.HALF_UP).format();
    }

    public static Result one(Request q, List<View_Rate_Card__mdt> rows) {
        Result res = new Result();
        Acct acct = resolveAccount(q, parseAllowed(q.allowedAccounts), res);
        if (acct == null) {
            res.found = false;
            return res;
        }
        res.accountId = acct.id;
        res.accountLabel = acct.label;
        Decimal qty = q.quantity;
        if (q.impressions != null && q.impressions > 0) {
            qty = q.impressions / 1000;
        }
        ViewGetRateCard.Result rc = ViewGetRateCard.lookup(rows, q.productCode, qty);
        res.found = rc.found;
        res.productCode = rc.productCode;
        if (!rc.found) {
            res.decision = 'not_found';
            res.buyerMessage = 'That product is not on the public rate card.';
            return res;
        }
        Boolean perThousand = rc.unitLabel != null && rc.unitLabel.contains('1,000');
        if (perThousand && q.impressions == null && qty != null && qty >= 100000) {
            qty = qty / 1000; // raw impressions passed as quantity
        }
        if (qty == null || qty <= 0) {
            qty = 1;
        }
        res.productName = rc.productName;
        res.unitLabel = rc.unitLabel;
        res.listUnitPrice = rc.listUnitPrice;
        res.quantity = qty;
        res.offeredUnitPrice = q.offeredUnitPrice;

        ViewPricingService.LineRequest lr = new ViewPricingService.LineRequest();
        lr.productCode = rc.productCode;
        lr.listUnitPrice = rc.listUnitPrice;
        lr.floorUnitPrice = rc.floorUnitPrice;
        lr.quantity = qty;
        lr.offeredUnitPrice = q.offeredUnitPrice;
        ViewPricingService.LineResult pr = ViewPricingService.priceOne(lr);
        Decimal prior = q.priorLinesTotal == null ? 0 : q.priorLinesTotal;
        String unit = perThousand ? ' CPM' : (rc.unitLabel == null ? '' : ' ' + rc.unitLabel);

        if (q.offeredUnitPrice == null) {
            res.decision = 'quote';
            res.lineTotal = pr.netTotal;
            res.grandTotal = (pr.netTotal + prior).setScale(2, RoundingMode.HALF_UP);
            res.buyerMessage = rc.productName + ': list ' + usd(rc.listUnitPrice) + unit + ' x ' + qty.format() + ' = ' + usd(res.lineTotal) + '.';
            return res;
        }
        if (pr.decision == 'accept') {
            res.decision = 'accept';
            res.lineTotal = pr.netTotal;
            res.grandTotal = (pr.netTotal + prior).setScale(2, RoundingMode.HALF_UP);
            res.buyerMessage = 'Accepted at ' + usd(q.offeredUnitPrice) + unit + ': total ' + usd(res.lineTotal) + '.';
            return res;
        }
        Decimal floor = pr.floorUnitPrice;
        Decimal counter;
        if (pr.decision == 'reject') {
            res.decision = 'counter';
            counter = floor;
            res.buyerMessage = 'We cannot accept ' + usd(q.offeredUnitPrice) + unit + '. Our counter is ' + usd(counter) + unit;
        } else {
            res.decision = 'needs_approval';
            counter = (rc.listUnitPrice * (100 - AUTO_ACCEPT_DISCOUNT_PCT) / 100).setScale(2, RoundingMode.HALF_UP);
            if (counter < floor) counter = floor;
            res.buyerMessage = usd(q.offeredUnitPrice) + unit + ' needs sign-off from our Sales Director. We can confirm ' + usd(counter) + unit + ' today';
        }
        res.counterUnitPrice = counter;
        res.counterTotal = (counter * qty).setScale(2, RoundingMode.HALF_UP);
        res.grandTotal = (res.counterTotal + prior).setScale(2, RoundingMode.HALF_UP);
        res.buyerMessage += ' (total ' + usd(res.counterTotal) + ').';
        return res;
    }
}
