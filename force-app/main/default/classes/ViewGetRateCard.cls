/**
 * Rate card lookup for the agent (get_rate_card). Reads View_Rate_Card__mdt by product code and quantity tier.
 * Product codes are normalized: names ("Homepage Takeover", "CTV") and tier-suffixed codes
 * (ADS_Homepage_Takeover_T2) resolve to the canonical Product_Code__c. Also returns the list line total
 * (list unit price x quantity) so totals come from Apex, not the model.
 */
public with sharing class ViewGetRateCard {
    public class Request {
        @InvocableVariable(required=true label='Product code or name')
        public String productCode;
        @InvocableVariable(required=false label='Quantity (CPM units or days)')
        public Decimal quantity;
    }

    public class Result {
        @InvocableVariable public String productCode;
        @InvocableVariable public String productName;
        @InvocableVariable public Decimal listUnitPrice;
        @InvocableVariable public Decimal floorUnitPrice;
        @InvocableVariable public Decimal listTotal;
        @InvocableVariable public String unitLabel;
        @InvocableVariable public Boolean found;
    }

    @InvocableMethod(label='View Get Rate Card (metadata)' description='List and floor unit price for one product and quantity tier, with the list line total.' category='View')
    public static List<Result> getRates(List<Request> requests) {
        List<View_Rate_Card__mdt> rows = [
            SELECT Product_Code__c, Product_Name__c, Min_Quantity__c, Max_Quantity__c, List_Price__c, Floor_Price__c, Unit_Label__c
            FROM View_Rate_Card__mdt
        ];
        List<Result> out = new List<Result>();
        for (Request req : requests) {
            out.add(lookup(rows, req.productCode, req.quantity));
        }
        return out;
    }

    public static String normalize(String raw, List<View_Rate_Card__mdt> rows) {
        if (String.isBlank(raw)) return null;
        String s = raw.trim();
        String key = s.toLowerCase().replaceAll('[^a-z0-9]', '');
        for (View_Rate_Card__mdt r : rows) {
            if (r.Product_Code__c != null && r.Product_Code__c.toLowerCase().replaceAll('[^a-z0-9]', '') == key) return r.Product_Code__c;
        }
        String stripped = key.replaceAll('t[0-9]$', '');
        for (View_Rate_Card__mdt r : rows) {
            if (r.Product_Code__c != null && r.Product_Code__c.toLowerCase().replaceAll('[^a-z0-9]', '') == stripped) return r.Product_Code__c;
        }
        if (key.contains('homepage') || key.contains('takeover')) return 'ADS_Homepage_Takeover';
        if (key.contains('ctv') || key.contains('connectedtv')) return 'ADS_CTV_Impressions';
        for (View_Rate_Card__mdt r : rows) {
            if (r.Product_Name__c != null && r.Product_Name__c.toLowerCase().replaceAll('[^a-z0-9]', '').contains(key)) return r.Product_Code__c;
        }
        return s;
    }

    public static Result lookup(List<View_Rate_Card__mdt> rows, String rawCode, Decimal quantity) {
        Result res = new Result();
        res.found = false;
        String code = normalize(rawCode, rows);
        res.productCode = code;
        Decimal qty = quantity == null ? 1 : quantity;
        View_Rate_Card__mdt best = null;
        for (View_Rate_Card__mdt r : rows) {
            if (r.Product_Code__c != code) continue;
            Decimal mn = r.Min_Quantity__c == null ? 0 : r.Min_Quantity__c;
            Decimal mx = r.Max_Quantity__c == null ? 999999999 : r.Max_Quantity__c;
            if (qty >= mn && qty <= mx && (best == null || mn > best.Min_Quantity__c)) best = r;
        }
        if (best == null) return res;
        res.found = true;
        res.productName = best.Product_Name__c;
        res.listUnitPrice = best.List_Price__c;
        res.floorUnitPrice = best.Floor_Price__c == null && best.List_Price__c != null
            ? (best.List_Price__c * 0.8).setScale(2, RoundingMode.HALF_UP) : best.Floor_Price__c;
        res.unitLabel = best.Unit_Label__c;
        res.listTotal = best.List_Price__c == null ? null : (best.List_Price__c * qty).setScale(2, RoundingMode.HALF_UP);
        return res;
    }
}
