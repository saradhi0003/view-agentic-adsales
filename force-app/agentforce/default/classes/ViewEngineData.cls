/**
 * The one place that reads the View engine tables out of Data 360.
 *
 * Data 360 names a data lake object after its stream plus a connector hash
 * (ViewAdEngine_<table>_<hash>__dll), and the Supabase PostgreSQL connector adds column suffixes,
 * so neither the object nor the field API names are known at build time. This class resolves both
 * from the global describe at runtime, caches the result, and hands callers untyped Row maps.
 * Every specialist action therefore depends on the logical table and column names in
 * data360/view-ingestion-api.yaml, never on a DLO API name.
 *
 * Read only. Nothing here writes, and no engine or CRM record is copied into view-af.
 * A missing stream degrades to an empty list, exactly like ViewSellerContext.
 */
public with sharing class ViewEngineData {
    // Engine tables (ViewAdEngine schema 1.2.0 / Supabase schema view_engine).
    public static final String DELIVERY_LOG = 'view_delivery_log';
    public static final String MEASUREMENT = 'view_measurement';
    public static final String MAKEGOOD = 'makegood';
    public static final String CREATIVE = 'creative';
    public static final String BRAND_SAFETY_RULE = 'view_brand_safety_rule';
    public static final String POLITICAL_RECORD = 'political_record';
    public static final String SEGMENT = 'view_segment';
    public static final String SEGMENT_SIZE = 'view_segment_size';
    public static final String CONSENT_RULE = 'view_consent_rule';
    public static final String REVSHARE_TERMS = 'revshare_terms';
    public static final String REVSHARE_SETTLEMENT = 'revshare_settlement';
    public static final String INVOICE = 'invoice';
    public static final String PAYMENT = 'payment';
    public static final String CREDIT_MEMO = 'credit_memo';
    public static final String FORECAST_SNAPSHOT = 'view_forecast_snapshot';
    public static final String QUOTA = 'quota';

    // Read-only view-rc CRM streams, used to find the seller and CSM on an account.
    public static final String ACCOUNT_STREAM = 'Account_ViewRC';
    public static final String USER_STREAM = 'User_ViewRC';

    /** One row, keyed by the logical column name. Accessors tolerate the column-suffix variants Data 360 produces. */
    public class Row {
        final Map<String, Object> values;

        public Row(Map<String, Object> values) {
            this.values = values == null ? new Map<String, Object>() : values;
        }

        public Object raw(String column) {
            if (column == null) {
                return null;
            }
            for (String variant : variants(column)) {
                if (values.containsKey(variant) && values.get(variant) != null) {
                    return values.get(variant);
                }
            }
            return null;
        }

        public String str(String column) {
            Object v = raw(column);
            return v == null ? null : String.valueOf(v);
        }

        public Decimal dec(String column) {
            String s = str(column);
            if (String.isBlank(s)) {
                return null;
            }
            try {
                return Decimal.valueOf(s);
            } catch (Exception e) {
                return null;
            }
        }

        public Integer intg(String column) {
            Decimal d = dec(column);
            return d == null ? null : d.intValue();
        }

        public Date dt(String column) {
            String s = str(column);
            if (String.isBlank(s)) {
                return null;
            }
            try {
                return Date.valueOf(s.length() > 10 ? s.substring(0, 10) : s);
            } catch (Exception e) {
                return null;
            }
        }

        public Boolean flag(String column) {
            String s = str(column);
            return String.isNotBlank(s) && (s.toLowerCase() == 'true' || s == '1' || s.toLowerCase() == 't');
        }
    }

    /** Test seam: stub a logical table so specialists can be covered without the DLO existing in the org. */
    @TestVisible
    static Map<String, List<Row>> stubbed = new Map<String, List<Row>>();

    @TestVisible
    static void stub(String table, List<Map<String, Object>> rows) {
        List<Row> out = new List<Row>();
        for (Map<String, Object> r : rows) {
            out.add(new Row(r));
        }
        stubbed.put(table.toLowerCase(), out);
    }

    @TestVisible
    static void clearStubs() {
        stubbed.clear();
    }

    static Map<String, String> resolvedObjects = new Map<String, String>();
    static Map<String, Schema.SObjectType> globalByLowerName;

    /** Global describe keyed by lower-case API name, built once per transaction. */
    static Map<String, Schema.SObjectType> globalDescribe() {
        if (globalByLowerName == null) {
            globalByLowerName = new Map<String, Schema.SObjectType>();
            for (String name : Schema.getGlobalDescribe().keySet()) {
                globalByLowerName.put(name.toLowerCase(), Schema.getGlobalDescribe().get(name));
            }
        }
        return globalByLowerName;
    }

    /** Resolved DLO/DMO API name for a logical table, or null when the stream is not mapped yet. */
    public static String resolveObject(String table) {
        if (String.isBlank(table)) {
            return null;
        }
        String key = table.toLowerCase();
        if (resolvedObjects.containsKey(key)) {
            return resolvedObjects.get(key);
        }
        String found = null;
        Map<String, Schema.SObjectType> global = globalDescribe();
        for (String candidate : new List<String>{ table, table + '__dll', table + '__dlm' }) {
            if (global.containsKey(candidate.toLowerCase())) {
                found = String.valueOf(global.get(candidate.toLowerCase()).getDescribe().getName());
                break;
            }
        }
        if (found == null) {
            // ViewAdEngine_<table>_<hash>__dll, or <table>_<hash>__dll from the PostgreSQL connector.
            List<String> prefixes = new List<String>{ 'viewadengine_' + key + '_', key + '_' };
            for (String name : global.keySet()) {
                if (!name.endsWith('__dll') && !name.endsWith('__dlm')) {
                    continue;
                }
                for (String prefix : prefixes) {
                    if (name.startsWith(prefix)) {
                        found = String.valueOf(global.get(name).getDescribe().getName());
                        break;
                    }
                }
                if (found != null) {
                    break;
                }
            }
        }
        resolvedObjects.put(key, found);
        return found;
    }

    static List<String> variants(String column) {
        String lower = column.toLowerCase();
        return new List<String>{
            column,
            column + '__c',
            lower,
            lower + '__c',
            lower + '_c__c',
            column.toUpperCase()
        };
    }

    static Map<String, String> fieldsByLowerName(String objectName) {
        Map<String, String> out = new Map<String, String>();
        Schema.SObjectType token = globalDescribe().get(objectName.toLowerCase());
        if (token == null) {
            return out;
        }
        for (Schema.SObjectField field : token.getDescribe().fields.getMap().values()) {
            String api = String.valueOf(field.getDescribe().getName());
            out.put(api.toLowerCase(), api);
        }
        return out;
    }

    static String resolveField(Map<String, String> fields, String column) {
        for (String variant : variants(column)) {
            if (fields.containsKey(variant.toLowerCase())) {
                return fields.get(variant.toLowerCase());
            }
        }
        return null;
    }

    /**
     * Rows from one logical table. `columns` and `equalFilters` keys are logical column names from the
     * ingestion schema (never user text); filter values are escaped. Returns an empty list when the
     * stream, the object or every requested column is missing.
     */
    public static List<Row> fetch(String table, List<String> columns, Map<String, String> equalFilters, Integer rowLimit) {
        if (stubbed.containsKey(String.isBlank(table) ? '' : table.toLowerCase())) {
            return filterStub(stubbed.get(table.toLowerCase()), equalFilters, rowLimit);
        }
        String objectName = resolveObject(table);
        if (objectName == null) {
            return new List<Row>();
        }
        Map<String, String> fields = fieldsByLowerName(objectName);
        if (fields.isEmpty()) {
            return new List<Row>();
        }
        Map<String, String> selected = new Map<String, String>();
        for (String column : columns) {
            String api = resolveField(fields, column);
            if (api != null) {
                selected.put(column, api);
            }
        }
        if (selected.isEmpty()) {
            return new List<Row>();
        }
        List<String> wheres = new List<String>();
        if (equalFilters != null) {
            for (String column : equalFilters.keySet()) {
                String api = resolveField(fields, column);
                String value = equalFilters.get(column);
                if (api == null || value == null) {
                    continue;
                }
                wheres.add(api + ' = \'' + String.escapeSingleQuotes(value) + '\'');
            }
        }
        String soql = 'SELECT ' + String.join(new List<String>(selected.values()), ', ') + ' FROM ' + objectName;
        if (!wheres.isEmpty()) {
            soql += ' WHERE ' + String.join(wheres, ' AND ');
        }
        soql += ' LIMIT ' + (rowLimit == null || rowLimit <= 0 ? 200 : rowLimit);
        List<Row> out = new List<Row>();
        try {
            for (SObject record : Database.query(soql)) {
                Map<String, Object> values = new Map<String, Object>();
                for (String column : selected.keySet()) {
                    try {
                        values.put(column, record.get(selected.get(column)));
                    } catch (Exception e) {
                        values.put(column, null);
                    }
                }
                out.add(new Row(values));
            }
        } catch (Exception e) {
            return new List<Row>();
        }
        return out;
    }

    static List<Row> filterStub(List<Row> rows, Map<String, String> equalFilters, Integer rowLimit) {
        List<Row> out = new List<Row>();
        Integer cap = rowLimit == null || rowLimit <= 0 ? 200 : rowLimit;
        for (Row r : rows) {
            Boolean match = true;
            if (equalFilters != null) {
                for (String column : equalFilters.keySet()) {
                    String want = equalFilters.get(column);
                    if (want == null) {
                        continue;
                    }
                    String have = r.str(column);
                    if (have == null || have.toLowerCase() != want.toLowerCase()) {
                        match = false;
                        break;
                    }
                }
            }
            if (match && out.size() < cap) {
                out.add(r);
            }
        }
        return out;
    }

    /** True when the logical table is reachable in this org (stub or mapped stream). */
    public static Boolean isAvailable(String table) {
        return stubbed.containsKey(String.isBlank(table) ? '' : table.toLowerCase()) || resolveObject(table) != null;
    }

    /** Sentence naming the tables a specialist read, for the orchestrator's Sources line. */
    public static String sourceNote(List<String> tables) {
        List<String> parts = new List<String>();
        for (String t : tables) {
            parts.add(t + (isAvailable(t) ? '' : ' (not mapped yet)'));
        }
        return String.join(parts, ', ');
    }
}
