/**
 * Read-only Data 360 access for the buyer-facing desk actions (buyer_inventory, buyer_account_insights).
 *
 * Runs Data 360 ANSI SQL through ConnectApi.CdpQuery. Apex has no supported call into the semantic query
 * engine, so SQL is the path here; every statement mirrors a metric already verified against the
 * View_Ad_Sales_Semantic model (buyer-connector/lib/metrics.js).
 *
 * Tests never reach Data 360: they register rows with stub(marker, rows), and any SQL containing that
 * marker returns them. Nothing here writes, and every value that goes into SQL passes through lit().
 */
public with sharing class ViewBuyerData {
    public static final String ACCOUNTS = '"Account_devsaradhi__dll"';
    public static final String ORDERS = '"Insertion_Order_c_devsaradhi__dlm"';
    public static final String FLIGHTS = '"Flight_c_devsaradhi__dlm"';
    public static final String DELIVERY = '"AdServer_Delivery_Daily__dlm"';
    public static final String INVOICES = '"ViewAdEngine_invoice_B990B332__dll"';
    public static final String AVAILS = '"ViewAdEngine_view_avail_forecas_F4F11EE9__dll"';
    public static final String PLACEMENTS = '"ViewAdEngine_view_placement_3C47E1A4__dll"';
    public static final Integer MAX_JSON = 3000;

    @TestVisible
    static Map<String, List<Map<String, Object>>> stubs;

    @TestVisible
    static void stub(String marker, List<Map<String, Object>> rows) {
        if (stubs == null) {
            stubs = new Map<String, List<Map<String, Object>>>();
        }
        stubs.put(marker, rows);
    }

    public static List<Map<String, Object>> query(String sql) {
        if (stubs != null) {
            for (String marker : stubs.keySet()) {
                if (sql.contains(marker)) {
                    return stubs.get(marker);
                }
            }
            return new List<Map<String, Object>>();
        }
        ConnectApi.CdpQueryInput input = new ConnectApi.CdpQueryInput();
        input.sql = sql;
        // V2 rows are plain value lists ordered by metadata.placeInOrder. (V1 rows wrap each value in an
        // internal type that fails when read, so V1 is not used.)
        ConnectApi.CdpQueryOutputV2 out = ConnectApi.CdpQuery.queryAnsiSqlV2(input);
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        if (out == null || out.data == null || out.metadata == null) {
            return rows;
        }
        Map<Integer, String> names = new Map<Integer, String>();
        for (String k : out.metadata.keySet()) {
            names.put(out.metadata.get(k).placeInOrder, k);
        }
        List<List<Object>> values = new List<List<Object>>();
        for (ConnectApi.CdpQueryV2Row r : out.data) {
            values.add(r.rowData);
        }
        rows.addAll(toRows(names, values));
        return rows;
    }

    /** Column position -> name, plus value lists -> one map per row, every value as text (or null). */
    @TestVisible
    static List<Map<String, Object>> toRows(Map<Integer, String> names, List<List<Object>> values) {
        List<Map<String, Object>> rows = new List<Map<String, Object>>();
        for (List<Object> data : values) {
            Map<String, Object> m = new Map<String, Object>();
            for (Integer i = 0; data != null && i < data.size(); i++) {
                Object v = data[i];
                m.put(names.get(i), v == null ? null : String.valueOf(v));
            }
            rows.add(m);
        }
        return rows;
    }

    /** SQL string literal with quotes doubled; never interpolate a value any other way. */
    public static String lit(String value) {
        return '\'' + (value == null ? '' : value.replace('\'', '\'\'')) + '\'';
    }

    public static String lit(Date value) {
        return 'CAST(' + lit(String.valueOf(value)) + ' AS DATE)';
    }

    /** Serialize, then drop trailing rows until the JSON fits MAX_JSON characters. */
    public static String fit(Map<String, Object> payload, String listKey) {
        String text = JSON.serialize(payload);
        List<Object> items = listKey == null ? null : (List<Object>) payload.get(listKey);
        while (text.length() > MAX_JSON && items != null && !items.isEmpty()) {
            items.remove(items.size() - 1);
            payload.put('truncated', true);
            text = JSON.serialize(payload);
        }
        return text.length() > MAX_JSON ? text.left(MAX_JSON) : text;
    }

    public static Date toDate(Object v) {
        if (v == null) {
            return null;
        }
        if (v instanceof Date) {
            return (Date) v;
        }
        String s = String.valueOf(v);
        return s.length() >= 10 ? Date.valueOf(s.left(10)) : null;
    }

    /** Whole numbers without decimals, others to 2 places (avoids 2.5E+6 or 18 trailing zeros in JSON). */
    public static Decimal tidy(Decimal d) {
        return d == d.round(System.RoundingMode.DOWN) ? d.setScale(0) : d.setScale(2, System.RoundingMode.HALF_UP);
    }

    public static Decimal toNum(Object v) {
        if (v == null) {
            return null;
        }
        if (v instanceof Decimal) {
            return tidy((Decimal) v);
        }
        try {
            return tidy(Decimal.valueOf(String.valueOf(v)));
        } catch (Exception e) {
            return null;
        }
    }
}
