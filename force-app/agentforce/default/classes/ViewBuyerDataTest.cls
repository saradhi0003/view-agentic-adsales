@IsTest
private class ViewBuyerDataTest {
    static Map<String, Object> row(Map<String, Object> m) {
        return m;
    }

    static ViewBuyerAccountInsights.Result insights(String company, String topic) {
        ViewBuyerAccountInsights.Request r = new ViewBuyerAccountInsights.Request();
        r.companyName = company;
        r.topic = topic;
        return ViewBuyerAccountInsights.run(new List<ViewBuyerAccountInsights.Request>{ r })[0];
    }

    static void stubBluepeakData() {
        ViewBuyerData.stub('SELECT DISTINCT a.Id__c', new List<Map<String, Object>>{
            new Map<String, Object>{ 'id' => 'ACC1', 'name' => 'Bluepeak Media' }
        });
        ViewBuyerData.stub('WITH d AS', new List<Map<String, Object>>{
            new Map<String, Object>{ 'flight' => 'FL-0001', 'product' => 'ADS_CTV_Impressions', 'start_date' => '2026-12-01', 'end_date' => '2026-12-31', 'goal' => 1000000, 'delivered' => 200000, 'expected' => 250000 },
            new Map<String, Object>{ 'flight' => 'FL-0002', 'product' => 'ADS_Display_Impressions', 'start_date' => '2027-02-01', 'end_date' => '2027-02-28', 'goal' => 500000, 'delivered' => 0, 'expected' => 0 }
        });
        ViewBuyerData.stub('o.Total_Amount_c__c AS contract_value', new List<Map<String, Object>>{
            new Map<String, Object>{ 'io' => 'IO-0001', 'status' => 'Activated', 'start_date' => '2026-12-01', 'end_date' => '2026-12-31', 'contract_value' => 84000 }
        });
        ViewBuyerData.stub('COUNT(*) AS invoices', new List<Map<String, Object>>{
            new Map<String, Object>{ 'invoices' => 2, 'billed' => 50000, 'open_amount' => 20000, 'overdue_amount' => 10000, 'next_due' => '2027-01-15' }
        });
        ViewBuyerData.stub('i.view_key__c AS invoice', new List<Map<String, Object>>{
            new Map<String, Object>{ 'invoice' => 'INV1', 'io' => 'IO-0001', 'amount' => 10000, 'status' => 'Sent', 'due_date' => '2026-01-01' },
            new Map<String, Object>{ 'invoice' => 'INV2', 'io' => 'IO-0001', 'amount' => 30000, 'status' => 'Paid', 'due_date' => '2026-02-01' }
        });
    }

    @IsTest
    static void accountMatchOverviewAndTopics() {
        ViewBuyerAccountInsights.modeOverride = true;
        stubBluepeakData();
        Test.startTest();
        ViewBuyerAccountInsights.Result res = insights('bluepeak media inc', 'overview');
        Test.stopTest();
        Assert.areEqual('ok', res.status);
        Assert.areEqual('Bluepeak Media', res.accountName);
        Map<String, Object> j = (Map<String, Object>) JSON.deserializeUntyped(res.json);
        List<Object> flights = (List<Object>) j.get('flights');
        Assert.areEqual(2, flights.size());
        Map<String, Object> f1 = (Map<String, Object>) flights[0];
        Assert.areEqual(80, Integer.valueOf(f1.get('pacing_pct')));
        Assert.areEqual('behind', f1.get('pacing'));
        Assert.areEqual('CTV', f1.get('product'));
        Assert.isFalse(res.json.containsIgnoreCase('net_cpm'), 'no internal pricing fields');
        Assert.isFalse(res.json.containsIgnoreCase('floor'), 'no floors');

        for (String t : new List<String>{ 'flights_pacing', 'delivery', 'ios', 'invoices', 'nonsense' }) {
            ViewBuyerAccountInsights.Result r = insights('Bluepeak Media', t);
            Assert.areEqual('ok', r.status, t);
            Assert.isTrue(r.json.length() <= ViewBuyerData.MAX_JSON, t);
        }
        Map<String, Object> inv = (Map<String, Object>) JSON.deserializeUntyped(insights('Bluepeak Media', 'invoices').json);
        Map<String, Object> first = (Map<String, Object>) ((List<Object>) inv.get('rows'))[0];
        Assert.areEqual('Overdue', first.get('status'));
    }

    @IsTest
    static void ambiguousMatchListsAtMostThree() {
        ViewBuyerAccountInsights.modeOverride = true;
        ViewBuyerData.stub('SELECT DISTINCT a.Id__c', new List<Map<String, Object>>{
            new Map<String, Object>{ 'id' => 'A1', 'name' => 'Bluepeak Holdings' },
            new Map<String, Object>{ 'id' => 'A2', 'name' => 'Bluepeak Media' },
            new Map<String, Object>{ 'id' => 'A3', 'name' => 'Bluepeak Social' },
            new Map<String, Object>{ 'id' => 'A4', 'name' => 'Bluepeak Studio' }
        });
        ViewBuyerAccountInsights.Result res = insights('Bluepeak', null);
        Assert.areEqual('ambiguous', res.status);
        Map<String, Object> j = (Map<String, Object>) JSON.deserializeUntyped(res.json);
        Assert.areEqual(3, ((List<Object>) j.get('candidates')).size());
        Assert.isFalse(res.json.contains('A1'), 'no ids or data for candidates');
    }

    @IsTest
    static void noMatchAndShortName() {
        ViewBuyerAccountInsights.modeOverride = true;
        ViewBuyerData.stub('SELECT DISTINCT a.Id__c', new List<Map<String, Object>>());
        Assert.areEqual('no_match', insights('Snackwave Foods', 'overview').status);
        Assert.areEqual('no_match', insights('ab', 'overview').status);
    }

    @IsTest
    static void modeOffReturnsHandoff() {
        ViewBuyerAccountInsights.modeOverride = false;
        stubBluepeakData();
        ViewBuyerAccountInsights.Result res = insights('Bluepeak Media', 'invoices');
        Assert.areEqual('handoff', res.status);
        Assert.isFalse(res.json.contains('INV1'));
        ViewBuyerAccountInsights.modeOverride = null;
        Assert.isNotNull(ViewBuyerAccountInsights.openMode());
    }

    @IsTest
    static void inventoryByProductAndMonth() {
        ViewBuyerData.stub('open_impressions', new List<Map<String, Object>>{
            new Map<String, Object>{ 'product' => 'CTV', 'month_start' => '2027-01-01', 'open_impressions' => 1250000, 'first_date' => '2027-01-01', 'last_date' => '2027-01-31' }
        });
        ViewBuyerInventory.Request r = new ViewBuyerInventory.Request();
        r.product = 'connected tv';
        r.startDate = Date.newInstance(2027, 1, 1);
        r.endDate = Date.newInstance(2027, 1, 31);
        ViewBuyerInventory.Result res = ViewBuyerInventory.run(new List<ViewBuyerInventory.Request>{ r })[0];
        Assert.areEqual('ok', res.status);
        Assert.isTrue(res.json.contains('January 2027'));
        Assert.isTrue(res.json.contains('"product":"CTV"'));

        ViewBuyerData.stub('open_impressions', new List<Map<String, Object>>());
        for (String p : new List<String>{ 'app', 'display', null }) {
            ViewBuyerInventory.Request r2 = new ViewBuyerInventory.Request();
            r2.product = p;
            Assert.areEqual('no_data', ViewBuyerInventory.run(new List<ViewBuyerInventory.Request>{ r2 })[0].status);
        }
    }

    @IsTest
    static void rowsFromQueryValues() {
        List<Map<String, Object>> rows = ViewBuyerData.toRows(
            new Map<Integer, String>{ 0 => 'name', 1 => 'n' },
            new List<List<Object>>{ new List<Object>{ 'Bluepeak Media', 5 }, new List<Object>{ null, 7.5 }, null }
        );
        Assert.areEqual(3, rows.size());
        Assert.areEqual('Bluepeak Media', rows[0].get('name'));
        Assert.areEqual('5', rows[0].get('n'));
        Assert.isNull(rows[1].get('name'));
        Assert.areEqual(7.5, ViewBuyerData.toNum(rows[1].get('n')));
    }

    @IsTest
    static void liveQueryFailsSafelyInTests() {
        // Data 360 is not reachable from tests: the action must still answer with a status, not throw.
        ViewBuyerData.stubs = null;
        ViewBuyerAccountInsights.modeOverride = true;
        ViewBuyerAccountInsights.Request r = new ViewBuyerAccountInsights.Request();
        r.companyName = 'Bluepeak Media';
        String st = ViewBuyerAccountInsights.run(new List<ViewBuyerAccountInsights.Request>{ r })[0].status;
        Assert.isTrue(st == 'error' || st == 'no_match' || st == 'ok', st);
    }

    @IsTest
    static void helpers() {
        Assert.areEqual('\'O\'\'Brien\'', ViewBuyerData.lit('O\'Brien'));
        Assert.isNull(ViewBuyerData.toDate(null));
        Assert.areEqual(Date.newInstance(2026, 1, 2), ViewBuyerData.toDate(Date.newInstance(2026, 1, 2)));
        Assert.isNull(ViewBuyerData.toNum('x'));
        Assert.isNull(ViewBuyerData.toNum(null));
        Assert.areEqual(5, ViewBuyerData.toNum(5));
        Assert.areEqual('2500000', JSON.serialize(ViewBuyerData.toNum('2500000.000000000000000000')));
        Assert.areEqual('33786.70', String.valueOf(ViewBuyerData.toNum('33786.7000000')));
        List<Object> items = new List<Object>();
        for (Integer i = 0; i < 400; i++) {
            items.add('row number ' + i);
        }
        String text = ViewBuyerData.fit(new Map<String, Object>{ 'rows' => items }, 'rows');
        Assert.isTrue(text.length() <= ViewBuyerData.MAX_JSON);
        Assert.isTrue(text.contains('truncated'));
        Assert.isTrue(ViewBuyerData.fit(new Map<String, Object>{ 'x' => 'y'.repeat(4000) }, null).length() <= ViewBuyerData.MAX_JSON);
    }
}
