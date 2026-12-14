/**
 * ViewEscalationReply: Slack thread replies land on the matching escalation, the buyer-safe part is
 * split from the internal part, and our own bot post is never read back as a reply.
 */
@IsTest
private class ViewEscalationReplyTest {
    static final String THREAD_TS = '1765512345.000100';

    static View_Escalation__c seedEscalation() {
        View_Escalation__c row = new View_Escalation__c(
            Escalation_Key__c = 'ESC-REPLY-1',
            Buyer_Id__c = 'BUYER-77',
            Account_Key__c = 'A007',
            Request_Type__c = 'Custom package',
            Summary__c = 'CTV at $20 CPM for a custom package',
            Status__c = 'Notified',
            Slack_Channel__c = 'C0VIEWDESK',
            Slack_Thread_Ts__c = THREAD_TS,
            Slack_Posted__c = true
        );
        insert row;
        return row;
    }

    static String slackEvent(String text, String user) {
        return JSON.serialize(
            new Map<String, Object>{
                'type' => 'event_callback',
                'event' => new Map<String, Object>{
                    'type' => 'message',
                    'channel' => 'C0VIEWDESK',
                    'thread_ts' => THREAD_TS,
                    'ts' => '1765512999.000200',
                    'user' => user,
                    'text' => text
                }
            }
        );
    }

    @IsTest
    static void slackEventReplyIsStoredSplitAndMarkedAnswered() {
        seedEscalation();

        ViewEscalationReply.Result result = ViewEscalationReply.handle(
            slackEvent('We can do $34 CPM for 2M impressions.\ninternal: hold at 33.60 unless they commit to Q1.', 'Priya Raman')
        );

        System.assertEquals(true, result.ok);
        System.assertEquals('Answered', result.status);
        System.assertEquals('ESC-REPLY-1', result.escalationKey);
        System.assert(result.message.contains('buyer-safe part is ready'), result.message);

        View_Escalation__c row = [
            SELECT Status__c, Reply_Text__c, Buyer_Reply__c, Internal_Note__c, Replied_By__c, Replied_At__c
            FROM View_Escalation__c
            WHERE Escalation_Key__c = 'ESC-REPLY-1'
        ];
        System.assertEquals('Answered', row.Status__c);
        System.assertEquals('We can do $34 CPM for 2M impressions.', row.Buyer_Reply__c);
        System.assert(row.Reply_Text__c.contains('internal:'), 'the raw reply is kept internally');
        System.assert(row.Internal_Note__c.contains('hold at 33.60'));
        System.assert(!row.Buyer_Reply__c.contains('33.60'), 'the internal line never reaches the buyer copy');
        System.assertEquals('Priya Raman', row.Replied_By__c);
        System.assertNotEquals(null, row.Replied_At__c);
    }

    @IsTest
    static void aReplyThatMentionsAFloorIsHeldBackFromTheBuyer() {
        seedEscalation();

        ViewEscalationReply.Result result = ViewEscalationReply.handle(slackEvent('Our floor is 33.60, so no.', 'Priya Raman'));

        System.assertEquals(true, result.ok);
        System.assert(result.message.contains('held back from the buyer'), result.message);
        View_Escalation__c row = [
            SELECT Buyer_Reply__c, Internal_Note__c, Status__c FROM View_Escalation__c WHERE Escalation_Key__c = 'ESC-REPLY-1'
        ];
        System.assertEquals(null, row.Buyer_Reply__c);
        System.assert(row.Internal_Note__c.contains('Held back from the buyer'));
        System.assertEquals('Answered', row.Status__c);
    }

    @IsTest
    static void plainBodyReplyAlsoWorks() {
        seedEscalation();
        ViewEscalationReply.Result result = ViewEscalationReply.handle(
            JSON.serialize(
                new Map<String, Object>{ 'threadTs' => THREAD_TS, 'replyText' => 'Happy to help, calling you now.', 'repliedBy' => 'Alex Chen' }
            )
        );
        System.assertEquals(true, result.ok);
        View_Escalation__c row = [SELECT Buyer_Reply__c, Replied_By__c FROM View_Escalation__c LIMIT 1];
        System.assertEquals('Happy to help, calling you now.', row.Buyer_Reply__c);
        System.assertEquals('Alex Chen', row.Replied_By__c);
    }

    @IsTest
    static void ourOwnBotPostIsNeverReadBackAsAReply() {
        seedEscalation();

        ViewEscalationReply.Result byBotId = ViewEscalationReply.handle(
            JSON.serialize(
                new Map<String, Object>{
                    'event' => new Map<String, Object>{ 'thread_ts' => THREAD_TS, 'text' => 'Buyer escalation ESC-1', 'bot_id' => 'B0VIEWBOT' }
                }
            )
        );
        System.assertEquals(false, byBotId.ok);
        System.assertEquals('ignored_bot', byBotId.status);

        ViewEscalationReply.Result bySubtype = ViewEscalationReply.handle(
            JSON.serialize(
                new Map<String, Object>{
                    'event' => new Map<String, Object>{ 'thread_ts' => THREAD_TS, 'text' => 'echo', 'subtype' => 'bot_message' }
                }
            )
        );
        System.assertEquals('ignored_bot', bySubtype.status);

        System.assertEquals('Notified', [SELECT Status__c FROM View_Escalation__c LIMIT 1].Status__c, 'still waiting on a person');
    }

    @IsTest
    static void handshakeEmptyBadAndIncompletePayloads() {
        ViewEscalationReply.Result handshake = ViewEscalationReply.handle('{"type":"url_verification","challenge":"abc123"}');
        System.assertEquals(true, handshake.ok);
        System.assertEquals('url_verification', handshake.status);
        System.assertEquals('abc123', handshake.challenge);

        System.assertEquals('empty_body', ViewEscalationReply.handle(null).status);
        System.assertEquals('empty_body', ViewEscalationReply.handle('   ').status);
        System.assertEquals('bad_json', ViewEscalationReply.handle('not json at all').status);
        System.assertEquals('missing_fields', ViewEscalationReply.handle('{"event":{"text":"hello"}}').status);
        System.assertEquals('missing_fields', ViewEscalationReply.handle('{"threadTs":"1.1"}').status);
    }

    @IsTest
    static void replyToAnUnknownThreadIsReported() {
        seedEscalation();
        ViewEscalationReply.Result result = ViewEscalationReply.handle(
            JSON.serialize(new Map<String, Object>{ 'threadTs' => '9999.0001', 'replyText' => 'who is this for?' })
        );
        System.assertEquals(false, result.ok);
        System.assertEquals('no_match', result.status);
        System.assertEquals('Notified', [SELECT Status__c FROM View_Escalation__c LIMIT 1].Status__c);
    }

    @IsTest
    static void restEntryPointReadsTheRequestBodyAndSetsTheStatusCode() {
        seedEscalation();
        RestRequest request = new RestRequest();
        request.requestUri = '/services/apexrest/view/escalation-reply';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(slackEvent('On it, I will call them today.', 'Priya Raman'));
        RestContext.request = request;
        RestContext.response = new RestResponse();

        ViewEscalationReply.Result result = ViewEscalationReply.capture();

        System.assertEquals(true, result.ok);
        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals('Answered', [SELECT Status__c FROM View_Escalation__c LIMIT 1].Status__c);

        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        ViewEscalationReply.Result noBody = ViewEscalationReply.capture();
        System.assertEquals(false, noBody.ok);
        System.assertEquals(202, RestContext.response.statusCode, 'nothing to retry, so not an error status');
    }
}
