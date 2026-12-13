/**
 * Tests for the "Ask View Sales Assistant" MCP tool. Every Data 360 read goes through the
 * ViewEngineData stub. Example data only.
 */
@IsTest
private class ViewAskSalesAssistantTest {
    static ViewAskSalesAssistant.Req req(String question, String accountName) {
        ViewAskSalesAssistant.Req r = new ViewAskSalesAssistant.Req();
        r.question = question;
        r.accountName = accountName;
        return r;
    }

    static void stubCrestline() {
        ViewEngineData.stub(
            ViewEngineData.ACCOUNT_STREAM,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'Name' => 'Crestline Bank', 'View_Key' => 'A013' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'LineKey' => 'FL0110', 'Date' => '2026-01-20', 'Expected' => 1000, 'Delivered' => 800, 'AvgFrequency' => 2.1
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.INVOICE,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'view_key' => 'INV0197', 'bill_to_account_key' => 'A013', 'insertion_order_key' => 'IO151',
                    'status' => 'Paid', 'amount' => 100, 'net_due' => 100, 'invoice_date' => '2026-12-06',
                    'due_date' => '2027-01-05', 'disputed' => false
                }
            }
        );
    }

    @IsTest
    static void pacingAndBillingGiveOneAnswer() {
        stubCrestline();
        Test.startTest();
        List<ViewAskSalesAssistant.Res> out = ViewAskSalesAssistant.ask(
            new List<ViewAskSalesAssistant.Req>{
                req('How is the CTV flight FL0110 pacing and is its last invoice paid?', 'Crestline Bank')
            }
        );
        Test.stopTest();
        System.assertEquals(1, out.size());
        ViewAskSalesAssistant.Res res = out[0];
        System.assert(res.specialistsUsed.contains('Delivery & Pacing'), res.specialistsUsed);
        System.assert(res.specialistsUsed.contains('Billing & Reconciliation'), res.specialistsUsed);
        System.assert(res.answer.startsWith('Crestline Bank: '), res.answer);
        System.assertEquals('Sources: ' + res.specialistsUsed, res.sources);
        System.assertEquals(false, res.needsMoneyActions);
    }

    @IsTest
    static void accountKeyInNameAndMissingLineKey() {
        stubCrestline();
        ViewAskSalesAssistant.Res res = ViewAskSalesAssistant.ask(
            new List<ViewAskSalesAssistant.Req>{ req('Is the flight pacing?', 'A013') }
        )[0];
        System.assert(res.specialistsUsed.contains('Delivery & Pacing'), res.specialistsUsed);
        System.assert(res.missingInputs.contains('lineKey'), res.missingInputs);
        System.assert(res.answer.contains('To go further'), res.answer);
    }

    @IsTest
    static void moneyQuestionNeverPrices() {
        ViewAskSalesAssistant.Res res = ViewAskSalesAssistant.ask(
            new List<ViewAskSalesAssistant.Req>{ req('What is the CPM price for CTV?', null) }
        )[0];
        System.assertEquals(true, res.needsMoneyActions);
        System.assert(res.specialistsUsed.contains('Deal Desk & Proposal'), res.specialistsUsed);
        System.assert(res.answer.contains('price_lines'), res.answer);
    }

    @IsTest
    static void fallbackAndBlank() {
        List<ViewAskSalesAssistant.Res> out = ViewAskSalesAssistant.ask(
            new List<ViewAskSalesAssistant.Req>{ req('Hello there', null), req('  ', null), null }
        );
        System.assertEquals(3, out.size());
        System.assertEquals(ViewOrchestrator.FALLBACK_SPECIALIST, out[0].specialistsUsed);
        System.assertEquals('none', out[1].specialistsUsed);
        System.assertEquals('question', out[2].missingInputs);
        System.assertEquals(0, ViewAskSalesAssistant.ask(null).size());
    }

    @IsTest
    static void everySpecialistRuns() {
        stubCrestline();
        ViewAskSalesAssistant.Res res = ViewAskSalesAssistant.ask(
            new List<ViewAskSalesAssistant.Req>{
                req(
                    'Exec brief for A013: pacing on FL0110, creative QA, political disclosure on IO151, audience ' +
                    'segment SEG001 consent, partner rev share, invoice INV0197, forecast for U003',
                    'Crestline Bank'
                )
            }
        )[0];
        for (String s : new List<String>{
            'Delivery & Pacing', 'Ad Ops & Creative QA', 'Political & Compliance', 'Audience & Privacy',
            'Partner Share', 'Billing & Reconciliation', 'RevOps Forecast', 'Executive Brief'
        }) {
            System.assert(res.specialistsUsed.contains(s), s + ' missing from ' + res.specialistsUsed);
        }
    }
}
