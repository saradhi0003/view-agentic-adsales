/**
 * The one place that reads the View engine tables out of Data 360.
 *
 * Data 360 names a data lake object after its stream plus a connector hash
 * (ViewAdEngine_<table>_<hash>__dll), and the Supabase PostgreSQL connector adds column suffixes,
 * so neither the object nor the field API names are known at build time. This class resolves both
 * at runtime, caches the result, and hands callers untyped Row maps. Every specialist action
 * therefore depends on the logical table and column names in data360/view-ingestion-api.yaml,
 * never on a DLO API name.
 *
 * Resolution order for one logical table, cheapest first, cached per transaction either way:
 *   1. the static cache, which also remembers that a stream is not mapped;
 *   2. a View_Engine_Table__mdt record, when an admin has pinned the DLO name;
 *   3. the exact stream name, through a single targeted describe;
 *   4. the __dll / __dlm index, built from ONE Schema.getGlobalDescribe() per transaction.
 * Nothing here calls Schema.getGlobalDescribe() or getDescribe() per object name: view-af holds
 * thousands of objects, and doing that burned the whole Apex CPU limit on its own.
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

    /** Counts every query()/fetch path in the transaction (stub or live). Used to guard against per-row loops. */
    @TestVisible
    static Integer queryInvocations = 0;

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
        queryInvocations = 0;
    }

    // One entry per logical table per transaction. Nulls are cached too, so a stream that is not
    // mapped yet is looked up once and every later read of it costs a map lookup.
    static Map<String, String> resolvedObjects = new Map<String, String>();
    static Map<String, Schema.SObjectType> resolvedTokens = new Map<String, Schema.SObjectType>();
    static Map<String, Map<String, String>> fieldsByObject = new Map<String, Map<String, String>>();
    static Map<String, String> mappedTables;
    static Map<String, Schema.SObjectType> lakeObjects;

    /** Test seam: pin a logical table the way a View_Engine_Table__mdt record would. */
    @TestVisible
    static void mapTable(String table, String objectApiName) {
        tableMappings();
        String key = table.toLowerCase();
        mappedTables.put(key, objectApiName);
        resolvedObjects.remove(key);
        resolvedTokens.remove(key);
    }

    @TestVisible
    static void clearResolution() {
        resolvedObjects.clear();
        resolvedTokens.clear();
        fieldsByObject.clear();
        mappedTables = null;
        lakeObjects = null;
    }

    /**
     * Admin mapping of a logical table to the DLO API name Data 360 actually created, which skips the
     * describe scan below entirely. getAll() costs no query. No mapping record ships with this repo, so
     * an org without one resolves exactly as it did before.
     */
    static Map<String, String> tableMappings() {
        if (mappedTables == null) {
            mappedTables = new Map<String, String>();
            for (View_Engine_Table__mdt mapping : View_Engine_Table__mdt.getAll().values()) {
                String table = String.isNotBlank(mapping.Logical_Table__c)
                    ? mapping.Logical_Table__c
                    : mapping.DeveloperName;
                if (String.isNotBlank(table) && String.isNotBlank(mapping.Object_API_Name__c)) {
                    mappedTables.put(table.trim().toLowerCase(), mapping.Object_API_Name__c.trim());
                }
            }
        }
        return mappedTables;
    }

    /**
     * The org's data lake and data model objects only, keyed by lower-case API name. Built from one
     * Schema.getGlobalDescribe() per transaction, with no getDescribe() call while scanning: that pair
     * of mistakes is what blew the CPU limit in view-af. An org with no streams mapped yields an empty
     * map, which is cached, so the scan below runs at most once per transaction.
     */
    static Map<String, Schema.SObjectType> lakeIndex() {
        if (lakeObjects == null) {
            lakeObjects = new Map<String, Schema.SObjectType>();
            Map<String, Schema.SObjectType> everyObject = Schema.getGlobalDescribe();
            for (String name : everyObject.keySet()) {
                String lower = name.toLowerCase();
                if (lower.endsWith('__dll') || lower.endsWith('__dlm')) {
                    lakeObjects.put(lower, everyObject.get(name));
                }
            }
        }
        return lakeObjects;
    }

    /** Token for one exact API name, without a global describe. Null when this org has no such object. */
    static Schema.SObjectType exactToken(String apiName) {
        if (String.isBlank(apiName)) {
            return null;
        }
        try {
            // DEFERRED: only the token is wanted here. Fields are described later, once, and only for
            // an object a specialist actually reads.
            List<Schema.DescribeSObjectResult> described = Schema.describeSObjects(
                new List<String>{ apiName },
                SObjectDescribeOptions.DEFERRED
            );
            return described.isEmpty() ? null : described[0].getSObjectType();
        } catch (Exception e) {
            // Nothing in this org answers to that name, so the stream is not mapped under it.
            return null;
        }
    }

    /** Resolved token for a logical table, or null when the stream is not mapped yet. */
    static Schema.SObjectType resolveToken(String table) {
        if (String.isBlank(table)) {
            return null;
        }
        String key = table.toLowerCase();
        if (resolvedTokens.containsKey(key)) {
            return resolvedTokens.get(key);
        }
        Schema.SObjectType found = exactToken(tableMappings().get(key));
        if (found == null) {
            found = exactToken(table);
        }
        if (found == null) {
            // The plain <table>__dll / <table>__dlm name, then ViewAdEngine_<table>_<hash>__dll or
            // <table>_<hash>__dll from the PostgreSQL connector. getDescribe() runs on the one match.
            Map<String, Schema.SObjectType> lake = lakeIndex();
            if (lake.containsKey(key + '__dll')) {
                found = lake.get(key + '__dll');
            } else if (lake.containsKey(key + '__dlm')) {
                found = lake.get(key + '__dlm');
            } else {
                String enginePrefix = 'viewadengine_' + key + '_';
                String plainPrefix = key + '_';
                for (String name : lake.keySet()) {
                    if (name.startsWith(enginePrefix) || name.startsWith(plainPrefix)) {
                        found = lake.get(name);
                        break;
                    }
                }
            }
        }
        resolvedTokens.put(key, found);
        resolvedObjects.put(key, found == null ? null : String.valueOf(found.getDescribe().getName()));
        return found;
    }

    /** Resolved DLO/DMO API name for a logical table, or null when the stream is not mapped yet. */
    public static String resolveObject(String table) {
        if (String.isBlank(table)) {
            return null;
        }
        String key = table.toLowerCase();
        if (!resolvedObjects.containsKey(key)) {
            resolveToken(table);
        }
        return resolvedObjects.get(key);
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

    /**
     * Field API names keyed lower case. One getDescribe() per object per transaction, and none per
     * field: String.valueOf(SObjectField) already yields the API name, while field.getDescribe()
     * inside this loop cost a describe per column on DLOs that carry hundreds of them.
     */
    static Map<String, String> fieldsByLowerName(Schema.SObjectType token) {
        if (token == null) {
            return new Map<String, String>();
        }
        String objectName = String.valueOf(token);
        if (fieldsByObject.containsKey(objectName)) {
            return fieldsByObject.get(objectName);
        }
        Map<String, String> out = new Map<String, String>();
        Map<String, Schema.SObjectField> fieldMap = token.getDescribe().fields.getMap();
        for (String key : fieldMap.keySet()) {
            String api = String.valueOf(fieldMap.get(key));
            out.put(api.toLowerCase(), api);
        }
        fieldsByObject.put(objectName, out);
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
        return query(table, columns, equalFilters, null, rowLimit);
    }

    /**
     * Every row whose `column` is one of `values`: the bulk form of fetch, so a caller handling a list
     * of requests resolves the whole batch in one query instead of one query per request inside a loop.
     */
    public static List<Row> fetchIn(String table, List<String> columns, String column, Set<String> values, Integer rowLimit) {
        if (String.isBlank(column) || values == null || values.isEmpty()) {
            return new List<Row>();
        }
        return query(table, columns, null, new Map<String, Set<String>>{ column => values }, rowLimit);
    }

    static List<Row> query(
        String table,
        List<String> columns,
        Map<String, String> equalFilters,
        Map<String, Set<String>> inFilters,
        Integer rowLimit
    ) {
        queryInvocations++;
        if (stubbed.containsKey(String.isBlank(table) ? '' : table.toLowerCase())) {
            return filterStub(stubbed.get(table.toLowerCase()), equalFilters, inFilters, rowLimit);
        }
        Schema.SObjectType token = resolveToken(table);
        String objectName = token == null ? null : resolveObject(table);
        if (objectName == null) {
            return new List<Row>();
        }
        Map<String, String> fields = fieldsByLowerName(token);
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
        if (inFilters != null) {
            for (String column : inFilters.keySet()) {
                String api = resolveField(fields, column);
                Set<String> values = inFilters.get(column);
                if (api == null || values == null || values.isEmpty()) {
                    continue;
                }
                List<String> quoted = new List<String>();
                for (String value : values) {
                    if (value != null) {
                        quoted.add('\'' + String.escapeSingleQuotes(value) + '\'');
                    }
                }
                if (quoted.isEmpty()) {
                    continue;
                }
                wheres.add(api + ' IN (' + String.join(quoted, ', ') + ')');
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

    static List<Row> filterStub(
        List<Row> rows,
        Map<String, String> equalFilters,
        Map<String, Set<String>> inFilters,
        Integer rowLimit
    ) {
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
            if (match && inFilters != null) {
                for (String column : inFilters.keySet()) {
                    Set<String> wanted = inFilters.get(column);
                    if (wanted == null || wanted.isEmpty()) {
                        continue;
                    }
                    Set<String> lowered = new Set<String>();
                    for (String want : wanted) {
                        if (want != null) {
                            lowered.add(want.toLowerCase());
                        }
                    }
                    String have = r.str(column);
                    if (have == null || !lowered.contains(have.toLowerCase())) {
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
