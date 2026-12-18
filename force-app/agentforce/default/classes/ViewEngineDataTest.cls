/**
 * ViewEngineData: Row accessors, the column-suffix variants Data 360 produces, the stub seam the
 * specialist actions use, and graceful degrade when a stream is not mapped.
 * No DLO exists in a scratch or orgfarm org, so every read path is exercised through the stub.
 */
@IsTest
private class ViewEngineDataTest {
    static final String MISSING_TABLE = 'view_no_such_engine_table';

    @IsTest
    static void rowReadsPlainColumns() {
        ViewEngineData.Row r = new ViewEngineData.Row(
            new Map<String, Object>{
                'LineKey' => 'F0101',
                'Delivered' => 900,
                'Completion' => 0.9,
                'Date' => '2026-12-01',
                'disputed' => 'true'
            }
        );
        System.assertEquals('F0101', r.str('LineKey'));
        System.assertEquals(900, r.intg('Delivered'));
        System.assertEquals(0.9, r.dec('Completion'));
        System.assertEquals(Date.newInstance(2026, 12, 1), r.dt('Date'));
        System.assertEquals(true, r.flag('disputed'));
    }

    @IsTest
    static void rowReadsSuffixedAndLowercasedColumns() {
        ViewEngineData.Row r = new ViewEngineData.Row(
            new Map<String, Object>{ 'LineKey__c' => 'F0202', 'delivered__c' => 50, 'share_pct_c__c' => 30 }
        );
        System.assertEquals('F0202', r.str('LineKey'), 'should fall back to the __c suffix');
        System.assertEquals(50, r.intg('Delivered'), 'should fall back to lower case plus __c');
        System.assertEquals(30, r.intg('share_pct'), 'should fall back to the _c__c suffix');
    }

    @IsTest
    static void rowReturnsNullForMissingAndUnparsableValues() {
        ViewEngineData.Row r = new ViewEngineData.Row(new Map<String, Object>{ 'Amount' => 'not-a-number', 'Week' => 'nope' });
        System.assertEquals(null, r.str('Nothing'));
        System.assertEquals(null, r.dec('Nothing'));
        System.assertEquals(null, r.intg('Nothing'));
        System.assertEquals(null, r.dt('Nothing'));
        System.assertEquals(null, r.dec('Amount'), 'unparsable number is null, not an exception');
        System.assertEquals(null, r.dt('Week'), 'unparsable date is null, not an exception');
        System.assertEquals(false, r.flag('Nothing'));
        System.assertEquals(null, r.raw(null));
        System.assertEquals(null, new ViewEngineData.Row(null).str('LineKey'));
    }

    @IsTest
    static void fetchReturnsStubbedRowsFilteredAndCapped() {
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'LineKey' => 'F0101', 'Expected' => 1000, 'Delivered' => 800 },
                new Map<String, Object>{ 'LineKey' => 'F0101', 'Expected' => 1000, 'Delivered' => 700 },
                new Map<String, Object>{ 'LineKey' => 'F0999', 'Expected' => 1000, 'Delivered' => 10 }
            }
        );
        List<ViewEngineData.Row> all = ViewEngineData.fetch(
            ViewEngineData.DELIVERY_LOG,
            new List<String>{ 'LineKey', 'Expected', 'Delivered' },
            null,
            null
        );
        System.assertEquals(3, all.size());
        List<ViewEngineData.Row> mine = ViewEngineData.fetch(
            ViewEngineData.DELIVERY_LOG,
            new List<String>{ 'LineKey', 'Delivered' },
            new Map<String, String>{ 'LineKey' => 'f0101' },
            null
        );
        System.assertEquals(2, mine.size(), 'filter matches case-insensitively');
        List<ViewEngineData.Row> capped = ViewEngineData.fetch(
            ViewEngineData.DELIVERY_LOG,
            new List<String>{ 'LineKey' },
            new Map<String, String>{ 'LineKey' => null },
            1
        );
        System.assertEquals(1, capped.size(), 'row limit applies and a null filter value is ignored');
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void fetchInFiltersBySetAndIgnoresBlank() {
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'LineKey' => 'FL_ACURA_CTV', 'Expected' => 10 },
                new Map<String, Object>{ 'LineKey' => 'FL_ACURA_DISP', 'Expected' => 20 },
                new Map<String, Object>{ 'LineKey' => 'FL0999', 'Expected' => 30 }
            }
        );
        List<ViewEngineData.Row> rows = ViewEngineData.fetchIn(
            ViewEngineData.DELIVERY_LOG,
            new List<String>{ 'LineKey', 'Expected' },
            'LineKey',
            new Set<String>{ 'FL_ACURA_CTV', 'FL_ACURA_DISP' },
            10
        );
        System.assertEquals(2, rows.size());
        System.assertEquals(
            0,
            ViewEngineData.fetchIn(ViewEngineData.DELIVERY_LOG, new List<String>{ 'LineKey' }, 'LineKey', new Set<String>(), 10)
                .size(),
            'empty value set returns no rows'
        );
        System.assertEquals(
            0,
            ViewEngineData.fetchIn(ViewEngineData.DELIVERY_LOG, new List<String>{ 'LineKey' }, null, new Set<String>{ 'x' }, 10)
                .size(),
            'blank column returns no rows'
        );
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void unmappedStreamDegradesToEmpty() {
        System.assertEquals(null, ViewEngineData.resolveObject(MISSING_TABLE));
        System.assertEquals(null, ViewEngineData.resolveObject(null));
        System.assertEquals(false, ViewEngineData.isAvailable(MISSING_TABLE));
        System.assertEquals(
            0,
            ViewEngineData.fetch(MISSING_TABLE, new List<String>{ 'record_id' }, null, 10).size(),
            'a stream that is not mapped yet reads as no rows'
        );
    }

    @IsTest
    static void availabilityAndSourceNote() {
        ViewEngineData.stub(ViewEngineData.QUOTA, new List<Map<String, Object>>{ new Map<String, Object>{ 'rep_key' => 'U01' } });
        System.assertEquals(true, ViewEngineData.isAvailable(ViewEngineData.QUOTA));
        String note = ViewEngineData.sourceNote(new List<String>{ ViewEngineData.QUOTA, MISSING_TABLE });
        System.assert(note.contains(ViewEngineData.QUOTA), 'names the table it read');
        System.assert(note.contains('not mapped yet'), 'flags the stream that is missing');
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void recordedMappingResolvesWithoutAScan() {
        // No View_Engine_Table__mdt record ships with the repo, so the mapping is seeded here exactly
        // as an admin would record the DLO name Data 360 created. View_Escalation__c stands in for a
        // DLO because it is the one object this phase deploys alongside the reader.
        ViewEngineData.mapTable(ViewEngineData.DELIVERY_LOG, 'View_Escalation__c');
        System.assertEquals(
            'View_Escalation__c',
            ViewEngineData.resolveObject(ViewEngineData.DELIVERY_LOG),
            'a recorded mapping wins over the describe scan'
        );
        System.assertEquals(true, ViewEngineData.isAvailable(ViewEngineData.DELIVERY_LOG));

        ViewEngineData.mapTable(ViewEngineData.MAKEGOOD, 'View_No_Such_Dlo__x');
        System.assertEquals(
            null,
            ViewEngineData.resolveObject(ViewEngineData.MAKEGOOD),
            'a stale mapping degrades to not mapped instead of throwing'
        );
        ViewEngineData.clearResolution();
    }

    @IsTest
    static void everyEngineTableResolvesInsideOneTransaction() {
        // The regression this guards: resolving one table used to call Schema.getGlobalDescribe() per
        // object name and then scan every name again per table, which hit the Apex CPU limit in view-af
        // (thousands of objects). Resolving all of them, twice, now costs one global describe.
        List<String> tables = new List<String>{
            ViewEngineData.DELIVERY_LOG,
            ViewEngineData.MEASUREMENT,
            ViewEngineData.MAKEGOOD,
            ViewEngineData.CREATIVE,
            ViewEngineData.BRAND_SAFETY_RULE,
            ViewEngineData.POLITICAL_RECORD,
            ViewEngineData.SEGMENT,
            ViewEngineData.SEGMENT_SIZE,
            ViewEngineData.CONSENT_RULE,
            ViewEngineData.REVSHARE_TERMS,
            ViewEngineData.REVSHARE_SETTLEMENT,
            ViewEngineData.INVOICE,
            ViewEngineData.PAYMENT,
            ViewEngineData.CREDIT_MEMO,
            ViewEngineData.FORECAST_SNAPSHOT,
            ViewEngineData.QUOTA,
            ViewEngineData.ACCOUNT_STREAM,
            ViewEngineData.USER_STREAM
        };
        Long before = Limits.getCpuTime();
        String note = ViewEngineData.sourceNote(tables);
        for (String table : tables) {
            System.assert(note.contains(table), 'the source note names ' + table);
            ViewEngineData.resolveObject(table);
            ViewEngineData.isAvailable(table);
        }
        Long used = Limits.getCpuTime() - before;
        System.assert(
            used < Limits.getLimitCpuTime() / 2,
            'resolving every engine table must stay well inside the CPU limit, used ' + used + 'ms'
        );
        ViewEngineData.clearResolution();
    }

    @IsTest
    static void realQueryPathIsSafeWhenNoDloExists() {
        // Exercises the SOQL branch (no stub). view-af has no engine DLO until the Data 360 streams are
        // mapped, so this must come back empty instead of throwing.
        Test.startTest();
        List<ViewEngineData.Row> rows = ViewEngineData.fetch(
            ViewEngineData.INVOICE,
            new List<String>{ 'view_key', 'amount', 'status' },
            new Map<String, String>{ 'bill_to_account_key' => 'A001' },
            5
        );
        Test.stopTest();
        System.assertNotEquals(null, rows);
    }
}
