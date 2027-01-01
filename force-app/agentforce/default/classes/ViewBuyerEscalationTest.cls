/**
 * Buyer Desk escalation: ViewBuyerEscalation, ViewSlackClient and ViewEscalationStatus.
 * The Slack callout is mocked with HttpCalloutMock and the Data 360 seller/CSM lookup uses the
 * ViewEngineData stub, so nothing here needs a Slack token or a mapped DLO.
 */
@IsTest
private class ViewBuyerEscalationTest {
    static String lastRequestBody;
    static String lastEndpoint;

    // Apex requires a custom exception name to end in Exception.
    class SlackMockException extends Exception {
    }

    class SlackMock implements HttpCalloutMock {
        Integer code;
        String body;
        Boolean throwIt;
        SlackMock(Integer code, String body, Boolean throwIt) {
            this.code = code;
            this.body = body;
            this.throwIt = throwIt;
        }
        public HttpResponse respond(HttpRequest request) {
            lastRequestBody = request.getBody();
            lastEndpoint = request.getEndpoint();
            if (throwIt) {
                throw new SlackMockException('Unauthorized endpoint, or the Named Credential is not configured yet');
            }
            HttpResponse response = new HttpResponse();
            response.setStatusCode(code);
            response.setBody(body);
            return response;
        }
    }

    static void mockOk() {
        Test.setMock(HttpCalloutMock.class, new SlackMock(200, '{"ok":true,"ts":"1765512345.000100","channel":"C0VIEWDESK"}', false));
    }

    static void stubCrmStreams() {
        ViewEngineData.stub(
            ViewEngineData.ACCOUNT_STREAM,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'Id__c' => 'A007', 'Name__c' => 'Crestline Motors', 'OwnerId__c' => 'U001', 'CSM_c__c' => 'U002' }
            }
        );
        ViewEngineData.stub(
            ViewEngineData.USER_STREAM,
            new List<Map<String, Object>>{
                new Map<String, Object>{ 'Id__c' => 'U001', 'Name__c' => 'Priya Raman', 'Email__c' => 'priya@view-demo.example' },
                new Map<String, Object>{ 'Id__c' => 'U002', 'Name__c' => 'Alex Chen', 'Email__c' => 'alex@view-demo.example' }
            }
        );
    }

    static ViewBuyerEscalation.Req customPackageRequest() {
        ViewBuyerEscalation.Req r = new ViewBuyerEscalation.Req();
        r.requestType = 'custom package';
        r.summary = 'Buyer wants CTV at $20 CPM as part of a custom package.';
        r.accountKey = 'A007';
        r.accountLabel = 'Crestline';
        r.buyerId = 'BUYER-77';
        r.sessionKey = 'SESSION-9';
        r.productCode = 'ADS_CTV_Impressions';
        r.requestedUnitPrice = 20;
        r.requestedQuantity = 2000;
        return r;
    }

    @IsTest
    static void escalationPostsToSlackResolvesTheSellerAndLogsTheRow() {
        stubCrmStreams();
        mockOk();

        Test.startTest();
        ViewBuyerEscalation.Res res = ViewBuyerEscalation.one(customPackageRequest());
        Test.stopTest();

        System.assertEquals(true, res.escalated);
        System.assertEquals(true, res.slackPosted);
        System.assertEquals('Notified', res.status);
        System.assertEquals('Priya', res.sellerFirstName, 'buyers never get more than the first name');
        System.assertNotEquals(null, res.escalationKey);
        System.assert(
            res.buyerMessage.contains('Handoff Reference ID: ' + res.escalationKey),
            'buyer must see the Handoff Reference ID: ' + res.buyerMessage
        );
        System.assert(res.buyerMessage.startsWith('A View seller is reviewing this and will reply here.'));
        System.assertNotEquals(null, res.recordId);
        System.assert(lastEndpoint.startsWith('callout:View_Slack'), lastEndpoint);
        System.assert(lastRequestBody.contains('Crestline Motors'), 'account name resolved from Data 360');
        System.assert(lastRequestBody.contains('priya@view-demo.example'), 'seller named in the internal post');
        System.assert(lastRequestBody.contains('Alex Chen'), 'CSM named in the internal post');
        System.assert(lastRequestBody.contains('Custom package'), 'request type normalised');
        System.assert(lastRequestBody.contains('price_lines'), 'the Slack post tells the seller where a price must come from');
        System.assert(lastRequestBody.contains('internal:'), 'reply instruction is in the post');
        System.assert(!lastRequestBody.containsIgnoreCase('floor'), 'no floor ever reaches the post');

        View_Escalation__c row = [
            SELECT
                Escalation_Key__c,
                Account_Key__c,
                Account_Label__c,
                Buyer_Id__c,
                Request_Type__c,
                Requested_Unit_Price__c,
                Status__c,
                Slack_Posted__c,
                Slack_Thread_Ts__c,
                Slack_Channel__c,
                Seller_Email__c,
                CSM_Email__c,
                Summary__c
            FROM View_Escalation__c
            LIMIT 1
        ];
        System.assertEquals(res.escalationKey, row.Escalation_Key__c);
        System.assertEquals('A007', row.Account_Key__c);
        System.assertEquals('Crestline Motors', row.Account_Label__c);
        System.assertEquals('BUYER-77', row.Buyer_Id__c);
        System.assertEquals('Custom package', row.Request_Type__c);
        System.assertEquals(20, row.Requested_Unit_Price__c.intValue(), 'stored as the buyer stated it');
        System.assertEquals('Notified', row.Status__c);
        System.assertEquals(true, row.Slack_Posted__c);
        System.assertEquals('1765512345.000100', row.Slack_Thread_Ts__c);
        System.assertEquals('C0VIEWDESK', row.Slack_Channel__c);
        System.assertEquals('priya@view-demo.example', row.Seller_Email__c);
        System.assertEquals('alex@view-demo.example', row.CSM_Email__c);
        ViewEngineData.clearStubs();
    }

    @IsTest
    static void escalationStillLogsWhenSlackIsNotConnected() {
        Test.setMock(HttpCalloutMock.class, new SlackMock(200, '{"ok":false,"error":"channel_not_found"}', false));

        Test.startTest();
        ViewBuyerEscalation.Res res = ViewBuyerEscalation.one(customPackageRequest());
        Test.stopTest();

        System.assertEquals(true, res.escalated, 'the row is still written');
        System.assertEquals(false, res.slackPosted);
        System.assertEquals('New', res.status);
        System.assertNotEquals(null, res.escalationKey);
        System.assert(
            res.buyerMessage.contains('Handoff Reference ID: ' + res.escalationKey),
            'buyer must see the Handoff Reference ID even when Slack is down: ' + res.buyerMessage
        );
        System.assert(res.buyerMessage.startsWith('A View seller is reviewing this and will reply here.'));
        System.assert(res.internalNote.contains('channel_not_found'), res.internalNote);

        View_Escalation__c row = [
            SELECT Status__c, Slack_Posted__c, Slack_Error__c, Slack_Thread_Ts__c, Summary__c
            FROM View_Escalation__c
            LIMIT 1
        ];
        System.assertEquals('New', row.Status__c);
        System.assertEquals(false, row.Slack_Posted__c);
        System.assertEquals('channel_not_found', row.Slack_Error__c);
        System.assertEquals(null, row.Slack_Thread_Ts__c, 'no thread to reply to when the post did not land');
        System.assert(row.Summary__c.contains('custom package'));
    }

    @IsTest
    static void slackTransportFailuresAllComeBackSoftly() {
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new SlackMock(500, 'gateway error', false));
        ViewSlackClient.PostResult http = ViewSlackClient.post(null, 'hello');
        System.assertEquals(false, http.posted);
        System.assertEquals('http_500', http.error);
        System.assertEquals(ViewSlackClient.DEFAULT_CHANNEL, http.channel, 'falls back to the escalation channel');
        Test.stopTest();

        ViewSlackClient.PostResult empty = ViewSlackClient.post('#other', '');
        System.assertEquals(false, empty.posted);
        System.assertEquals('empty_message', empty.error);
        System.assertEquals('#other', empty.channel);
    }

    @IsTest
    static void slackExceptionIsCaughtAndCredentialsAreNeverStored() {
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new SlackMock(200, '', true));
        ViewSlackClient.PostResult thrown = ViewSlackClient.post(null, 'hello');
        Test.stopTest();
        System.assertEquals(false, thrown.posted);
        System.assert(thrown.error.contains('Named Credential'), thrown.error);

        System.assertEquals('redacted_credential_in_error', ViewSlackClient.scrub('bad token xoxb-123-456'));
        System.assertEquals('redacted_credential_in_error', ViewSlackClient.scrub('Authorization: Bearer abc'));
        System.assertEquals(null, ViewSlackClient.scrub(null));
        System.assertEquals(240, ViewSlackClient.scrub('e'.repeat(400)).length(), 'error text is capped for the 255 char field');
    }

    @IsTest
    static void workspaceIdReadsMetadataThenFallsBackToTheDemoPlaceholder() {
        System.assertEquals('T000VIEWDEMO', ViewSlackClient.workspaceId(), 'demo metadata or the Apex fallback');
        ViewSlackClient.workspaceOverride = 'T000OVERRIDE';
        System.assertEquals('T000OVERRIDE', ViewSlackClient.workspaceId());
        ViewSlackClient.workspaceOverride = null;
    }

    @IsTest
    static void escalationRefusesWithoutASummary() {
        ViewBuyerEscalation.Req blank = new ViewBuyerEscalation.Req();
        blank.requestType = 'human';
        ViewBuyerEscalation.Res res = ViewBuyerEscalation.one(blank);
        System.assertEquals(false, res.escalated);
        System.assertEquals('not_escalated', res.status);
        System.assert(res.buyerMessage.contains('Tell me in one line'));
        System.assertEquals(0, [SELECT COUNT() FROM View_Escalation__c], 'nothing is logged and nothing is posted');

        System.assertEquals(false, ViewBuyerEscalation.one(null).escalated);
    }

    @IsTest
    static void requestTypeNormalisesAndFirstNameIsJustTheFirstName() {
        System.assertEquals('Below floor', ViewBuyerEscalation.normalizeType('BELOW FLOOR'));
        System.assertEquals('Off rate card', ViewBuyerEscalation.normalizeType('off_rate_card'));
        System.assertEquals('Delivery complaint', ViewBuyerEscalation.normalizeType('my delivery is short'));
        System.assertEquals('Asked for a person', ViewBuyerEscalation.normalizeType('can I talk to a person'));
        System.assertEquals('Other', ViewBuyerEscalation.normalizeType('something else entirely'));
        System.assertEquals('Other', ViewBuyerEscalation.normalizeType(null));
        System.assertEquals('Priya', ViewBuyerEscalation.firstName('Priya Raman'));
        System.assertEquals(null, ViewBuyerEscalation.firstName(null));
    }

    @IsTest
    static void redactionKeepsInternalLinesAndWithholdsForbiddenWords() {
        ViewBuyerEscalation.Redaction split = ViewBuyerEscalation.redact(
            'We can do $34 CPM for that package.\ninternal: hold at 33.60 unless they commit to Q1.'
        );
        System.assertEquals(false, split.withheld);
        System.assertEquals('We can do $34 CPM for that package.', split.buyerSafe);
        System.assert(split.internalOnly.contains('hold at 33.60'));
        System.assert(!split.buyerSafe.contains('33.60'), 'internal line never reaches the buyer-safe copy');

        ViewBuyerEscalation.Redaction banned = ViewBuyerEscalation.redact('Our floor is 33.60 so no.');
        System.assertEquals(true, banned.withheld);
        System.assertEquals(null, banned.buyerSafe);
        System.assert(banned.internalOnly.contains('Held back from the buyer'));

        ViewBuyerEscalation.Redaction playbook = ViewBuyerEscalation.redact('Checked the playbook, we can help.');
        System.assertEquals(true, playbook.withheld);

        ViewBuyerEscalation.Redaction onlyInternal = ViewBuyerEscalation.redact('internal: ignore this buyer');
        System.assertEquals(true, onlyInternal.withheld);
        System.assertEquals(null, onlyInternal.buyerSafe);

        ViewBuyerEscalation.Redaction nothing = ViewBuyerEscalation.redact(null);
        System.assertEquals(true, nothing.withheld);
    }

    static View_Escalation__c escalationRow(String key, String buyerId, String status) {
        return new View_Escalation__c(
            Escalation_Key__c = key,
            Buyer_Id__c = buyerId,
            Account_Key__c = 'A007',
            Request_Type__c = 'Custom package',
            Summary__c = 'CTV at $20 CPM',
            Status__c = status,
            Slack_Thread_Ts__c = key + '-ts'
        );
    }

    @IsTest
    static void statusWaitsThenRelaysOnlyTheBuyerSafeReply() {
        // Separate buyer ids: two rows inserted together share a CreatedDate, so ORDER BY would tie.
        View_Escalation__c waiting = escalationRow('ESC-1', 'BUYER-78', 'Notified');
        View_Escalation__c answered = escalationRow('ESC-2', 'BUYER-77', 'Answered');
        answered.Buyer_Reply__c = 'We can do $34 CPM for 2M impressions.';
        answered.Reply_Text__c = 'We can do $34 CPM for 2M impressions.\ninternal: floor is 33.60';
        answered.Internal_Note__c = 'floor is 33.60';
        answered.Replied_By__c = 'Priya Raman';
        answered.Replied_At__c = Datetime.now();
        insert new List<View_Escalation__c>{ waiting, answered };

        ViewEscalationStatus.Req byKey = new ViewEscalationStatus.Req();
        byKey.buyerId = 'BUYER-78';
        byKey.escalationKey = 'ESC-1';
        ViewEscalationStatus.Res pending = ViewEscalationStatus.one(byKey);
        System.assertEquals(true, pending.found);
        System.assertEquals(false, pending.answered);
        System.assert(
            pending.buyerMessage.startsWith(ViewEscalationStatus.WAITING_MESSAGE),
            pending.buyerMessage
        );
        System.assert(
            pending.buyerMessage.contains('Handoff Reference ID: ESC-1'),
            'waiting status must keep the Handoff Reference ID visible: ' + pending.buyerMessage
        );
        System.assertEquals(null, pending.replyText);

        ViewEscalationStatus.Req latest = new ViewEscalationStatus.Req();
        latest.buyerId = 'BUYER-77';
        latest.accountKey = 'A007';
        ViewEscalationStatus.Res reply = ViewEscalationStatus.status(new List<ViewEscalationStatus.Req>{ latest })[0];
        System.assertEquals(true, reply.answered);
        System.assertEquals('ESC-2', reply.escalationKey, 'the escalation for this verified buyer');
        System.assertEquals('Priya', reply.repliedByFirstName);
        System.assertEquals('We can do $34 CPM for 2M impressions.', reply.replyText);
        System.assert(reply.buyerMessage.startsWith('Priya says:'));
        System.assert(!reply.buyerMessage.contains('33.60'), 'the internal note never reaches the buyer');
    }

    @IsTest
    static void statusWithholdsAReplyThatSlippedPastTheWriteTimeRedaction() {
        View_Escalation__c row = escalationRow('ESC-3', 'BUYER-77', 'Answered');
        row.Buyer_Reply__c = 'Our floor is 33.60, take it or leave it.';
        row.Replied_By__c = 'Priya Raman';
        insert row;

        ViewEscalationStatus.Req r = new ViewEscalationStatus.Req();
        r.buyerId = 'BUYER-77';
        ViewEscalationStatus.Res res = ViewEscalationStatus.one(r);
        System.assertEquals(true, res.answered);
        System.assertEquals(null, res.replyText);
        System.assertEquals(ViewEscalationStatus.WITHHELD_MESSAGE, res.buyerMessage);
    }

    @IsTest
    static void statusIsScopedToTheVerifiedBuyer() {
        insert escalationRow('ESC-4', 'BUYER-77', 'Notified');

        ViewEscalationStatus.Req otherBuyer = new ViewEscalationStatus.Req();
        otherBuyer.buyerId = 'BUYER-99';
        ViewEscalationStatus.Res nothing = ViewEscalationStatus.one(otherBuyer);
        System.assertEquals(false, nothing.found, 'another buyer escalation is never visible');
        System.assertEquals(ViewEscalationStatus.NOT_FOUND_MESSAGE, nothing.buyerMessage);

        ViewEscalationStatus.Req noSession = new ViewEscalationStatus.Req();
        ViewEscalationStatus.Res refused = ViewEscalationStatus.one(noSession);
        System.assertEquals(false, refused.found);
        System.assertEquals(ViewEscalationStatus.NO_SESSION_MESSAGE, refused.buyerMessage);
        System.assertEquals(false, ViewEscalationStatus.one(null).found);
    }
}
