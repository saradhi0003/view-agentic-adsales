@IsTest
private class ViewReplayServiceTest {
    private static ViewReplayService.Rules rules() {
        ViewReplayService.Rules r = new ViewReplayService.Rules();
        r.floorCpm = 33.60;
        r.walkAwayCpm = 35.00;
        return r;
    }

    @IsTest static void decideNegotiationAgainstFloorAndWalkAway() {
        ViewReplayService.Rules r = rules();
        System.assertEquals('reject', ViewReplayService.decide('counter', 20.00, r));
        System.assertEquals('counter', ViewReplayService.decide('counter', 33.60, r));
        System.assertEquals('accept', ViewReplayService.decide('counter', 36.12, r));
        System.assertEquals('no offer', ViewReplayService.decide('quote', null, r));
    }

    @IsTest static void walkAwayNeverBelowFloor() {
        ViewReplayService.Rules r = rules();
        r.walkAwayCpm = 30.00; // looser than the floor: the floor still wins
        System.assertEquals('reject', ViewReplayService.decide('counter', 31.00, r));
    }

    @IsTest static void pacingAndScoring() {
        ViewReplayService.Rules r = rules();
        System.assertEquals('alert', ViewReplayService.decide('pacing', 59.9, r));
        System.assertEquals('no alert', ViewReplayService.decide('pacing', 98, r));
        System.assertEquals('match', ViewReplayService.score('pacing', 'alert', 'makegood case opened'));
        System.assertEquals('miss', ViewReplayService.score('counter', 'accept', 'rejected below floor'));
        System.assertEquals('match', ViewReplayService.score('counter', 'reject', 'Rejected below floor'));
        System.assertEquals('unscored', ViewReplayService.score('other', 'not replayed', 'anything'));
    }

    @IsTest static void parsesPriceLikeNumbers() {
        System.assert(ViewReplayService.firstNumber('Acme 2M CTV at 33.60') == 33.60);
        System.assert(ViewReplayService.firstNumber('2,000,000 impressions, buyer 36.12') == 36.12);
        System.assert(ViewReplayService.firstNumber('pacing 60%') == 60);
        System.assertEquals(null, ViewReplayService.firstNumber(''));
    }

    @IsTest static void classifyFallsBackToTopic() {
        System.assertEquals('counter', ViewReplayService.classify(null, 'Negotiation'));
        System.assertEquals('pacing', ViewReplayService.classify('', 'Delivery & Pacing'));
        System.assertEquals('makegood', ViewReplayService.classify('Makegood', null));
    }

    @IsTest static void nightlyRunWritesShadowRowsOnceAndIsIdempotent() {
        insert new List<Agent_Run_Log__c>{
            new Agent_Run_Log__c(View_Key__c = 'R1', Topic__c = 'Negotiation', Decision_Type__c = 'counter', Input__c = 'Acme 20.00', Outcome__c = 'rejected below floor'),
            new Agent_Run_Log__c(View_Key__c = 'R2', Topic__c = 'Negotiation', Decision_Type__c = 'counter', Input__c = 'Acme 36.12', Outcome__c = 'accepted'),
            new Agent_Run_Log__c(View_Key__c = 'R3', Topic__c = 'Delivery & Pacing', Decision_Type__c = 'pacing', Input__c = 'FL0001 pacing 59.9%', Outcome__c = 'alert raised'),
            new Agent_Run_Log__c(View_Key__c = 'R4', Topic__c = 'Executive Brief', Decision_Type__c = 'brief', Input__c = 'weekly brief')
        };
        ViewReplayService.Request req = new ViewReplayService.Request();
        req.maxRows = 50;
        req.playbookVersion = 'v1';
        Test.startTest();
        List<ViewReplayService.Result> out = ViewReplayService.runNightly(new List<ViewReplayService.Request>{ req });
        ViewReplayService.runNightly(new List<ViewReplayService.Request>{ req });
        Test.stopTest();
        System.assertEquals(4, out[0].evaluated);
        System.assertEquals(3, out[0].matched);
        System.assertEquals(1, out[0].unscored);
        List<Agent_Run_Log__c> shadows = [SELECT Shadow__c, Backend__c, Playbook_Version__c FROM Agent_Run_Log__c WHERE Shadow__c = true];
        System.assertEquals(4, shadows.size(), 'second run the same night updates, not duplicates');
        System.assertEquals('flow', shadows[0].Backend__c);
        System.assertEquals('v1', shadows[0].Playbook_Version__c);
    }

    @IsTest static void defaultsWhenNoRequest() {
        List<ViewReplayService.Result> out = ViewReplayService.runNightly(null);
        System.assertEquals(0, out[0].evaluated);
        ViewReplayService.Rules r = ViewReplayService.loadRules('v1');
        System.assert(r.walkAwayCpm >= r.floorCpm);
    }
}
