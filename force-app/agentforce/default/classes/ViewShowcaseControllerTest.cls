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

    static void stubLiveFeeds() {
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
    }

    @IsTest
    static void buyerHandoffSellerApproveAndOpsRevops() {
        Test.setMock(HttpCalloutMock.class, new SlackMock());
        stubLiveFeeds();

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
        System.assert(sellerApprove.reply.contains('Seller Approved'), sellerApprove.reply);
        System.assert(!sellerApprove.reply.contains('check_seller_reply'), sellerApprove.reply);
        System.assert(!sellerList.reply.contains('reply_to_handoff'), sellerList.reply);

        ViewShowcaseController.ChatResult buyerStatus = ViewShowcaseController.sendMessage(
            'buyer',
            'What is the handoff status?'
        );
        System.assertEquals(true, buyerStatus.state.handoffs.size() > 0);

        ViewOpsPacing.activeScopeCache.clear();
        ViewEngineData.queryInvocations = 0;
        Integer calloutsBefore = Limits.getCallouts();
        ViewShowcaseController.ChatResult ops = ViewShowcaseController.sendMessage(
            'ops',
            'How is CTV and Display pacing for active flights?'
        );
        System.assert(String.isNotBlank(ops.reply), 'Ad Ops must always return a chat reply');
        System.assert(ops.reply.contains('CTV') || ops.reply.contains('Active') || ops.reply.contains('pacing'), ops.reply);
        System.assert(!ops.reply.contains('seed_showcase'), ops.reply);
        System.assert(!ops.reply.contains('price_lines'), ops.reply);
        System.assertNotEquals(null, ops.state.pacingPctLabel);
        System.assertEquals(true, String.isNotBlank(ops.state.paceLabelHuman));
        System.assertEquals(true, String.isNotBlank(ops.state.pacingAggregate), ops.state.pacingAggregate);
        System.assert(
            Limits.getCallouts() - calloutsBefore <= 10,
            'Ad Ops showcase turn must stay under 10 callouts; used ' + (Limits.getCallouts() - calloutsBefore)
        );
        System.assert(
            ViewEngineData.queryInvocations <= 8,
            'Ad Ops + live-state refresh must not query per flight; got ' + ViewEngineData.queryInvocations
        );

        ViewShowcaseController.ChatResult revops = ViewShowcaseController.sendMessage(
            'revops',
            'What is the Q2 forecast and CPM margin outlook?'
        );
        System.assert(revops.reply.contains('2026-Q2') || revops.reply.contains('Team'), revops.reply);
        System.assert(!revops.reply.contains('price_lines'), revops.reply);
        System.assert(!revops.reply.contains('7005513.830000'), revops.reply);
        System.assert(revops.state.commitLabel != null && revops.state.commitLabel.startsWith('$'), revops.state.commitLabel);
        System.assertEquals(true, String.isNotBlank(revops.state.forecastStateHuman));

        ViewShowcaseController.LiveState reset = ViewShowcaseController.resetDemo();
        System.assertEquals('Holding Company Acura', reset.accountLabel);
        Test.stopTest();
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void blankMessageAndUnknownPersona() {
        stubLiveFeeds();
        ViewShowcaseController.ChatResult blank = ViewShowcaseController.sendMessage('buyer', '  ');
        System.assert(blank.reply.contains('Type a message'));
        System.assertNotEquals(null, blank.state);
        ViewShowcaseController.ChatResult unknown = ViewShowcaseController.sendMessage('ghost', 'hello');
        System.assert(unknown.reply.contains('Unknown persona'));
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void buyerListPriceAndHelpPaths() {
        stubLiveFeeds();
        ViewShowcaseController.ChatResult listPrice = ViewShowcaseController.sendMessage(
            'buyer',
            'What is the list price for CTV?'
        );
        System.assert(listPrice.reply.contains('42.00'), listPrice.reply);

        ViewShowcaseController.ChatResult help = ViewShowcaseController.sendMessage('buyer', 'hello there');
        System.assert(help.reply.contains('custom package') || help.reply.contains('handoff'), help.reply);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void sellerApproveWithoutOpenHandoffAndOpsFamilies() {
        stubLiveFeeds();
        ViewShowcaseController.ChatResult noOpen = ViewShowcaseController.sendMessage('seller', 'Approve the handoff');
        System.assert(noOpen.reply.contains('No open handoff') || noOpen.reply.contains('open'), noOpen.reply);

        ViewShowcaseController.ChatResult displayOnly = ViewShowcaseController.sendMessage(
            'ops',
            'How is Display pacing looking?'
        );
        System.assertNotEquals(null, displayOnly.reply);

        ViewShowcaseController.ChatResult ctvOnly = ViewShowcaseController.sendMessage(
            'ops',
            'How is CTV pacing looking?'
        );
        System.assertNotEquals(null, ctvOnly.reply);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void getLiveStateWithoutFeedsStillReturnsAccountShell() {
        ViewEngineData.clearStubs();
        ViewShowcaseController.LiveState state = ViewShowcaseController.getLiveState();
        System.assertEquals('Holding Company Acura', state.accountLabel);
        System.assertEquals('A_ACURA', state.accountKey);
        System.assertNotEquals(null, state.quotes);
        System.assertNotEquals(null, state.handoffs);
        System.assertNotEquals(null, state.refreshedAt);
    }
}
