/**
 * buyer_account_insights: one named account's campaigns, pacing, delivery, invoices or insertion orders.
 *
 * Open account mode (View_Buyer_Setting__mdt.Default.Open_Account_Mode__c, demo only): the company name the
 * buyer types is enough. With the switch off this returns {"status":"handoff"} and reads nothing.
 *
 * Guardrails enforced here, not only in the agent instructions:
 *  - one account per answer: every query is filtered to the single resolved account id;
 *  - an ambiguous name returns at most 3 candidate names and no data;
 *  - no cost, margin, floor, net CPM or booked-CPM-versus-floor fields are selected at all.
 */
public with sharing class ViewBuyerAccountInsights {
    public static final Set<String> TOPICS = new Set<String>{ 'overview', 'flights_pacing', 'delivery', 'invoices', 'ios' };

    @TestVisible
    static Boolean modeOverride;

    public class Request {
        @InvocableVariable(label='Company name' description='The company the buyer says they are with, exactly as typed.' required=true)
        public String companyName;
        @InvocableVariable(label='Topic' description='overview, flights_pacing, delivery, invoices or ios. Defaults to overview.')
        public String topic;
        @InvocableVariable(label='Start date' description='Optional: only flights, orders or invoices on or after this date.')
        public Date startDate;
        @InvocableVariable(label='End date' description='Optional: only flights, orders or invoices on or before this date.')
        public Date endDate;
    }

    public class Result {
        @InvocableVariable(label='Insights JSON' description='Short JSON for this one account, or candidates, or a status.')
        public String json;
        @InvocableVariable(label='Status' description='ok, ambiguous, no_match, handoff or error')
        public String status;
        @InvocableVariable(label='Account name' description='The matched account name, when status is ok.')
        public String accountName;
    }

    @InvocableMethod(label='Buyer Account Insights' description='Read-only campaigns, pacing, delivery, invoices or orders for ONE named account.')
    public static List<Result> run(List<Request> requests) {
        List<Result> out = new List<Result>();
        for (Request r : requests) {
            out.add(one(r));
        }
        return out;
    }

    public static Boolean openMode() {
        if (modeOverride != null) {
            return modeOverride;
        }
        View_Buyer_Setting__mdt s = View_Buyer_Setting__mdt.getInstance('Default');
        return s != null && s.Open_Account_Mode__c == true;
    }

    static Result status(String s, Map<String, Object> extra) {
        Result r = new Result();
        r.status = s;
        Map<String, Object> payload = new Map<String, Object>{ 'status' => s };
        if (extra != null) {
            payload.putAll(extra);
        }
        r.json = ViewBuyerData.fit(payload, null);
        return r;
    }

    static Result one(Request r) {
        if (!openMode()) {
            return status('handoff', new Map<String, Object>{ 'note' => 'Account data is not available in chat. Collect the details and hand off to a seller.' });
        }
        String name = r.companyName == null ? '' : r.companyName.trim();
        if (name.length() < 3) {
            return status('no_match', new Map<String, Object>{ 'note' => 'Ask for the full company name.' });
        }
        String topic = r.topic == null || !TOPICS.contains(r.topic.trim().toLowerCase()) ? 'overview' : r.topic.trim().toLowerCase();
        try {
            List<Map<String, Object>> matches = resolve(name);
            if (matches.isEmpty()) {
                return status('no_match', new Map<String, Object>{ 'note' => 'No account by that name. Carry on as a new buyer.' });
            }
            if (matches.size() > 1) {
                List<String> names = new List<String>();
                for (Map<String, Object> m : matches) {
                    if (names.size() < 3) {
                        names.add(String.valueOf(m.get('name')));
                    }
                }
                return status('ambiguous', new Map<String, Object>{ 'candidates' => names, 'note' => 'Ask which one they mean.' });
            }
            String accountId = String.valueOf(matches[0].get('id'));
            String accountName = String.valueOf(matches[0].get('name'));
            Map<String, Object> payload = new Map<String, Object>{ 'status' => 'ok', 'account' => accountName, 'topic' => topic, 'as_of' => String.valueOf(Date.today()) };
            String listKey = 'rows';
            if (topic == 'overview') {
                payload.put('orders', orders(accountId, r));
                payload.put('flights', flights(accountId, r));
                payload.put('invoices', invoiceSummary(accountId, r));
                listKey = 'flights';
            } else if (topic == 'ios') {
                payload.put('rows', orders(accountId, r));
            } else if (topic == 'invoices') {
                payload.put('summary', invoiceSummary(accountId, r));
                payload.put('rows', invoices(accountId, r));
            } else {
                payload.put('rows', flights(accountId, r));
            }
            Result res = new Result();
            res.status = 'ok';
            res.accountName = accountName;
            res.json = ViewBuyerData.fit(payload, listKey);
            return res;
        } catch (Exception e) {
            return status('error', new Map<String, Object>{ 'note' => 'Account data is unavailable right now. Offer a seller.' });
        }
    }

    /** Case-insensitive: an exact name wins; otherwise names containing the text; otherwise names containing its first long word. */
    @TestVisible
    static List<Map<String, Object>> resolve(String name) {
        String n = name.toLowerCase().replaceAll('[^a-z0-9&\' ]', ' ').normalizeSpace();
        for (String suffix : new List<String>{ ' inc', ' llc', ' ltd', ' corp', ' co' }) {
            if (n.endsWith(suffix)) {
                n = n.removeEnd(suffix).trim();
            }
        }
        String pattern = n.replace('%', '').replace('_', '');
        List<Map<String, Object>> rows = ViewBuyerData.query(
            'SELECT DISTINCT a.Id__c AS id, a.Name__c AS name FROM ' + ViewBuyerData.ACCOUNTS + ' a ' +
            'WHERE LOWER(a.Name__c) LIKE ' + ViewBuyerData.lit('%' + pattern + '%') + ' ORDER BY 2 LIMIT 10'
        );
        if (rows.isEmpty()) {
            for (String word : pattern.split(' ')) {
                if (word.length() >= 4) {
                    rows = ViewBuyerData.query(
                        'SELECT DISTINCT a.Id__c AS id, a.Name__c AS name FROM ' + ViewBuyerData.ACCOUNTS + ' a ' +
                        'WHERE LOWER(a.Name__c) LIKE ' + ViewBuyerData.lit('%' + word + '%') + ' ORDER BY 2 LIMIT 10'
                    );
                    break;
                }
            }
        }
        for (Map<String, Object> row : rows) {
            if (String.valueOf(row.get('name')).toLowerCase() == n) {
                return new List<Map<String, Object>>{ row };
            }
        }
        return rows;
    }

    /** The account's orders: it is the advertiser OR the bill-to (agency) account. */
    static String ordersOf(String accountId) {
        return '(o.Account_c__c = ' + ViewBuyerData.lit(accountId) + ' OR o.Bill_To_Account_c__c = ' + ViewBuyerData.lit(accountId) + ')';
    }

    static String range(String startCol, String endCol, Request r) {
        String w = '';
        if (r.startDate != null) {
            w += ' AND CAST(' + endCol + ' AS DATE) >= ' + ViewBuyerData.lit(r.startDate);
        }
        if (r.endDate != null) {
            w += ' AND CAST(' + startCol + ' AS DATE) <= ' + ViewBuyerData.lit(r.endDate);
        }
        return w;
    }

    static List<Object> orders(String accountId, Request r) {
        List<Object> out = new List<Object>();
        for (Map<String, Object> row : ViewBuyerData.query(
            'SELECT o.Name__c AS io, o.Status_c__c AS status, o.Effective_Date_c__c AS start_date, o.End_Date_c__c AS end_date, ' +
            'o.Total_Amount_c__c AS contract_value FROM ' + ViewBuyerData.ORDERS + ' o WHERE ' + ordersOf(accountId) +
            range('o.Effective_Date_c__c', 'o.End_Date_c__c', r) + ' ORDER BY o.Effective_Date_c__c DESC LIMIT 10'
        )) {
            out.add(new Map<String, Object>{
                'io' => row.get('io'), 'status' => row.get('status'),
                'start' => String.valueOf(ViewBuyerData.toDate(row.get('start_date'))), 'end' => String.valueOf(ViewBuyerData.toDate(row.get('end_date'))),
                'contract_value' => ViewBuyerData.toNum(row.get('contract_value'))
            });
        }
        return out;
    }

    /** Pacing: delivered vs expected-to-date (goal x elapsed / total days), the pacing_pct definition. */
    static List<Object> flights(String accountId, Request r) {
        Date today = Date.today();
        String start = 'CAST(f.Start_Date_c__c AS DATE)';
        String fin = 'CAST(f.End_Date_c__c AS DATE)';
        String asOf = ViewBuyerData.lit(today);
        List<Object> out = new List<Object>();
        for (Map<String, Object> row : ViewBuyerData.query(
            'WITH d AS (SELECT flight_id__c AS k, SUM(impressions__c) AS delivered FROM ' + ViewBuyerData.DELIVERY +
            ' WHERE CAST(delivery_date__c AS DATE) <= ' + asOf + ' GROUP BY flight_id__c) ' +
            'SELECT f.Name__c AS flight, f.Product_Code_c__c AS product, ' + start + ' AS start_date, ' + fin + ' AS end_date, ' +
            'f.Goal_Impressions_c__c AS goal, COALESCE(d.delivered, 0) AS delivered, ' +
            'CASE WHEN ' + asOf + ' < ' + start + ' THEN 0 ELSE CAST(f.Goal_Impressions_c__c AS DOUBLE PRECISION) * (LEAST(' + asOf + ', ' + fin + ') - ' + start + ' + 1) / (' + fin + ' - ' + start + ' + 1) END AS expected ' +
            'FROM ' + ViewBuyerData.FLIGHTS + ' f JOIN ' + ViewBuyerData.ORDERS + ' o ON o.Id__c = f.Insertion_Order_c__c ' +
            'LEFT JOIN d ON d.k = f.View_Key_c__c WHERE ' + ordersOf(accountId) +
            range('f.Start_Date_c__c', 'f.End_Date_c__c', r) + ' ORDER BY ' + fin + ' DESC LIMIT 10'
        )) {
            Decimal goal = ViewBuyerData.toNum(row.get('goal'));
            Decimal delivered = ViewBuyerData.toNum(row.get('delivered'));
            Decimal expected = ViewBuyerData.toNum(row.get('expected'));
            Date s = ViewBuyerData.toDate(row.get('start_date'));
            Date e = ViewBuyerData.toDate(row.get('end_date'));
            Decimal pacing = expected != null && expected > 0 ? (delivered * 100 / expected).setScale(0) : null;
            String state = s != null && today < s ? 'not started' : (e != null && today > e ? 'ended' : 'live');
            String label = pacing == null ? state : (pacing < 90 ? 'behind' : (pacing > 110 ? 'ahead' : 'on pace'));
            out.add(new Map<String, Object>{
                'flight' => row.get('flight'),
                'product' => String.valueOf(row.get('product')).removeStart('ADS_').removeEnd('_Impressions'),
                'dates' => String.valueOf(s) + ' to ' + String.valueOf(e),
                'state' => state,
                'goal_impressions' => goal,
                'delivered_impressions' => delivered,
                'delivered_pct_of_goal' => goal != null && goal > 0 ? (delivered * 100 / goal).setScale(0) : null,
                'pacing_pct' => pacing,
                'pacing' => label
            });
        }
        return out;
    }

    static String invoicesOf(String accountId) {
        return 'FROM ' + ViewBuyerData.INVOICES + ' i JOIN ' + ViewBuyerData.ORDERS + ' o ON o.View_Key_c__c = i.insertion_order_key__c WHERE ' + ordersOf(accountId);
    }

    static Map<String, Object> invoiceSummary(String accountId, Request r) {
        List<Map<String, Object>> rows = ViewBuyerData.query(
            'SELECT COUNT(*) AS invoices, SUM(i.amount__c) AS billed, ' +
            'SUM(CASE WHEN COALESCE(i.status__c, \'\') <> \'Paid\' THEN i.amount__c ELSE 0 END) AS open_amount, ' +
            'SUM(CASE WHEN COALESCE(i.status__c, \'\') <> \'Paid\' AND CAST(i.due_date__c AS DATE) < ' + ViewBuyerData.lit(Date.today()) + ' THEN i.amount__c ELSE 0 END) AS overdue_amount, ' +
            'MIN(CASE WHEN COALESCE(i.status__c, \'\') <> \'Paid\' AND CAST(i.due_date__c AS DATE) >= ' + ViewBuyerData.lit(Date.today()) + ' THEN CAST(i.due_date__c AS DATE) END) AS next_due ' +
            invoicesOf(accountId) + range('i.invoice_date__c', 'i.invoice_date__c', r)
        );
        Map<String, Object> row = rows.isEmpty() ? new Map<String, Object>() : rows[0];
        return new Map<String, Object>{
            'invoices' => ViewBuyerData.toNum(row.get('invoices')),
            'billed' => ViewBuyerData.toNum(row.get('billed')),
            'open' => ViewBuyerData.toNum(row.get('open_amount')),
            'overdue' => ViewBuyerData.toNum(row.get('overdue_amount')),
            'next_due_date' => String.valueOf(ViewBuyerData.toDate(row.get('next_due')))
        };
    }

    static List<Object> invoices(String accountId, Request r) {
        Date today = Date.today();
        List<Object> out = new List<Object>();
        for (Map<String, Object> row : ViewBuyerData.query(
            'SELECT i.view_key__c AS invoice, o.Name__c AS io, i.amount__c AS amount, i.status__c AS status, i.due_date__c AS due_date ' +
            invoicesOf(accountId) + range('i.invoice_date__c', 'i.invoice_date__c', r) +
            ' ORDER BY CASE WHEN COALESCE(i.status__c, \'\') <> \'Paid\' THEN 0 ELSE 1 END, i.due_date__c LIMIT 12'
        )) {
            Date due = ViewBuyerData.toDate(row.get('due_date'));
            String st = String.valueOf(row.get('status'));
            Boolean unpaid = st != 'Paid';
            out.add(new Map<String, Object>{
                'invoice' => row.get('invoice'), 'io' => row.get('io'),
                'amount' => ViewBuyerData.toNum(row.get('amount')),
                'status' => unpaid && due != null && due < today ? 'Overdue' : st,
                'due' => String.valueOf(due),
                'days_overdue' => unpaid && due != null && due < today ? due.daysBetween(today) : 0
            });
        }
        return out;
    }
}
