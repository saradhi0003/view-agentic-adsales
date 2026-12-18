/**
 * View Agentforce Showcase controller: live state, persona chat, reset.
 */
@IsTest
private class ViewShowcaseControllerTest {
    class SlackMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(200);
            response.setBody('{"ok":true,"ts":"1765600000.000100","channel":"C0VIEWDESK"}');
            return response;
        }
    }

    @IsTest
    static void buyerHandoffSellerApproveAndOpsRevops() {
        Test.setMock(HttpCalloutMock.class, new SlackMock());
        ViewEngineData.stub(
            ViewEngineData.DELIVERY_LOG,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'LineKey' => 'FL_ACURA_CTV',
                    'Date' => '2026-12-01',
                    'Expected' => 100000,
                    'Delivered' => 70000,
                    'AvgFrequency' => 2
                },
                new Map<String, Object>{
                    'LineKey' => 'FL_ACURA_DISP',
                    'Date' => '2026-12-01',
                    'Expected' => 50000,
                    'Delivered' => 49000,
                    'AvgFrequency' => 1
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.FORECAST_SNAPSHOT,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'RepKey' => 'U001',
                    'Week' => '2026-06-01',
                    'Commit' => 420000,
                    'BestCase' => 500000,
                    'Actual' => 210000
                }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.QUOTA,
            new List<Map<String, Object>>{
                new Map<String, Object>{
                    'kind' => 'Quota',
                    'rep_key' => 'U001',
                    'rep_name' => 'Maya Chen',
                    'quarter' => '2026-Q2',
                    'quota' => 500000,
                    'territory' => 'Hyderabad Metro'
                }
            }
        );

        Test.startTest();
        ViewShowcaseController.LiveState state = ViewShowcaseController.getLiveState();
        System.assertEquals('Holding Company Acura', state.accountLabel);
        System.assertEquals(true, state.pacingPct != null);
        System.assert(state.forecastSummary != null);

        ViewShowcaseController.ChatResult buyer = ViewShowcaseController.sendMessage(
            'buyer',
            'Can I get CTV at $20 CPM for a custom package?'
        );
        System.assert(buyer.reply.contains('Handoff Reference ID'), buyer.reply);
        System.assertNotEquals(null, buyer.handoffKey);

        ViewShowcaseController.ChatResult sellerList = ViewShowcaseController.sendMessage(
            'seller',
            'List open buyer handoffs'
        );
        System.assert(sellerList.reply.contains(buyer.handoffKey), sellerList.reply);

        ViewShowcaseController.ChatResult sellerApprove = ViewShowcaseController.sendMessage(
            'seller',
            'Approve handoff ' + buyer.handoffKey
        );
        System.assert(sellerApprove.reply.contains('Seller Approved') || sellerApprove.reply.contains('check_seller_reply'), sellerApprove.reply);

        ViewShowcaseController.ChatResult buyerStatus = ViewShowcaseController.sendMessage(
            'buyer',
            'What is the handoff status?'
        );
        System.assertEquals(true, buyerStatus.state.handoffs.size() > 0);

        ViewShowcaseController.ChatResult ops = ViewShowcaseController.sendMessage(
            'ops',
            'Summarize CTV and Display flight inventory and pacing'
        );
        System.assert(ops.reply.contains('CTV') || ops.reply.contains('Active'), ops.reply);

        ViewShowcaseController.ChatResult revops = ViewShowcaseController.sendMessage(
            'revops',
            'What is the Q2 forecast and CPM margin outlook?'
        );
        System.assert(revops.reply.contains('2026-Q2') || revops.reply.contains('Team'), revops.reply);

        ViewShowcaseController.LiveState reset = ViewShowcaseController.resetDemo();
        System.assertEquals('Holding Company Acura', reset.accountLabel);
        Test.stopTest();
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void blankMessageAndUnknownPersona() {
        ViewShowcaseController.ChatResult blank = ViewShowcaseController.sendMessage('buyer', '  ');
        System.assert(blank.reply.contains('Type a message'));
        ViewShowcaseController.ChatResult unknown = ViewShowcaseController.sendMessage('ghost', 'hello');
        System.assert(unknown.reply.contains('Unknown persona'));
    }
}
