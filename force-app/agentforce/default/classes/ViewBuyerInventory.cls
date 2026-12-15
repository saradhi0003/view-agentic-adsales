/**
 * buyer_inventory: open (unsold) impressions by product and month, from the avails forecast feed.
 * Open = forecast - booked - held. No account data of any kind is read or returned.
 */
public with sharing class ViewBuyerInventory {
    public class Request {
        @InvocableVariable(label='Product' description='CTV, Web or App. Leave empty for all products.')
        public String product;
        @InvocableVariable(label='Start date' description='First day to include (YYYY-MM-DD). Defaults to today.')
        public Date startDate;
        @InvocableVariable(label='End date' description='Last day to include (YYYY-MM-DD). Defaults to 90 days after the start.')
        public Date endDate;
    }

    public class Result {
        @InvocableVariable(label='Inventory JSON' description='Open impressions by product and month, plus the dates the forecast covers.')
        public String json;
        @InvocableVariable(label='Status' description='ok, no_data or error')
        public String status;
    }

    @InvocableMethod(label='Buyer Inventory' description='Open impressions by product and month for buyers. No account data.')
    public static List<Result> run(List<Request> requests) {
        List<Result> out = new List<Result>();
        for (Request r : requests) {
            out.add(one(r));
        }
        return out;
    }

    static String product(String raw) {
        String p = raw == null ? '' : raw.trim().toLowerCase();
        if (p.contains('ctv') || p.contains('tv') || p.contains('video') || p.contains('stream')) {
            return 'CTV';
        }
        if (p.contains('app') || p.contains('mobile')) {
            return 'App';
        }
        if (p.contains('web') || p.contains('display') || p.contains('banner')) {
            return 'Web';
        }
        return null;
    }

    static Result one(Request r) {
        Result res = new Result();
        Date startD = r.startDate == null ? Date.today() : r.startDate;
        Date endD = r.endDate == null || r.endDate < startD ? startD.addDays(90) : r.endDate;
        String prod = product(r.product);
        try {
            String d = 'CAST(v.Date__c AS DATE)';
            String sql =
                'SELECT p.Surface__c AS product, DATE_TRUNC(\'month\', ' + d + ') AS month_start, ' +
                'SUM(v.ForecastImps__c - v.Booked__c - v.Held__c) AS open_impressions, SUM(v.ForecastImps__c) AS forecast_impressions, ' +
                'MIN(' + d + ') AS first_date, MAX(' + d + ') AS last_date ' +
                'FROM ' + ViewBuyerData.AVAILS + ' v JOIN ' + ViewBuyerData.PLACEMENTS + ' p ON p.PlacementId__c = v.PlacementId__c ' +
                'WHERE ' + d + ' >= ' + ViewBuyerData.lit(startD) + ' AND ' + d + ' <= ' + ViewBuyerData.lit(endD) +
                (prod == null ? '' : ' AND p.Surface__c = ' + ViewBuyerData.lit(prod)) +
                ' GROUP BY 1, 2 ORDER BY 1, 2';
            List<Object> rows = new List<Object>();
            for (Map<String, Object> row : ViewBuyerData.query(sql)) {
                Date m = ViewBuyerData.toDate(row.get('month_start'));
                rows.add(new Map<String, Object>{
                    'product' => row.get('product'),
                    'month' => m == null ? null : DateTime.newInstance(m.year(), m.month(), 1).format('MMMM yyyy'),
                    'open_impressions' => ViewBuyerData.toNum(row.get('open_impressions')),
                    'forecast_dates' => String.valueOf(ViewBuyerData.toDate(row.get('first_date'))) + ' to ' + String.valueOf(ViewBuyerData.toDate(row.get('last_date')))
                });
            }
            Map<String, Object> payload = new Map<String, Object>{
                'status' => rows.isEmpty() ? 'no_data' : 'ok',
                'requested' => String.valueOf(startD) + ' to ' + String.valueOf(endD),
                'product' => prod == null ? 'all' : prod,
                'rows' => rows,
                'note' => rows.isEmpty()
                    ? 'The avails forecast does not cover these dates yet. Offer to have a seller confirm availability, or quote at list price now.'
                    : 'Open impressions are forecast, not guaranteed until booked. Prices come only from buyer_quote.'
            };
            res.status = (String) payload.get('status');
            res.json = ViewBuyerData.fit(payload, 'rows');
        } catch (Exception e) {
            res.status = 'error';
            res.json = JSON.serialize(new Map<String, Object>{ 'status' => 'error', 'note' => 'Inventory is unavailable right now. Offer a seller.' });
        }
        return res;
    }
}
