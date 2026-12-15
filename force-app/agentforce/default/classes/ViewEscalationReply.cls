/**
 * Reply capture for buyer escalations: POST /services/apexrest/view/escalation-reply
 *
 * Takes either a Slack Events API message payload or a plain {threadTs, replyText, repliedBy} body,
 * matches the escalation on Slack_Thread_Ts__c, stores the raw reply internally, stores the redacted
 * buyer-safe part separately, and sets the status to Answered. View_Buyer_Desk then reads it through
 * escalation_status.
 *
 * Access: the endpoint needs an authenticated Salesforce integration user. Give that user only the
 * View_Escalation_Desk permission set; no secret is held in this class or in the repo. Replies posted
 * by our own bot are ignored, so the escalation post itself is never captured as a reply.
 */
@RestResource(urlMapping='/view/escalation-reply/*')
global with sharing class ViewEscalationReply {
    global class Result {
        global Boolean ok;
        global String status;
        global String escalationKey;
        global String message;
        /** Echoed back for the Slack url_verification handshake only. */
        global String challenge;
    }

    @HttpPost
    global static Result capture() {
        RestRequest request = RestContext.request;
        String body = request == null || request.requestBody == null ? null : request.requestBody.toString();
        Result out = handle(body);
        if (RestContext.response != null) {
            RestContext.response.statusCode = out.ok == true ? 200 : 202;
        }
        return out;
    }

    /** All of the logic, so it can be exercised without a RestRequest. */
    public static Result handle(String body) {
        Result out = new Result();
        out.ok = false;
        if (String.isBlank(body)) {
            out.status = 'empty_body';
            out.message = 'No payload.';
            return out;
        }
        Map<String, Object> payload;
        try {
            payload = (Map<String, Object>) JSON.deserializeUntyped(body);
        } catch (Exception e) {
            out.status = 'bad_json';
            out.message = 'Payload is not JSON.';
            return out;
        }
        if (payload.get('challenge') != null) {
            out.ok = true;
            out.status = 'url_verification';
            out.challenge = String.valueOf(payload.get('challenge'));
            out.message = 'Handshake answered.';
            return out;
        }

        Map<String, Object> event = payload.get('event') instanceof Map<String, Object>
            ? (Map<String, Object>) payload.get('event')
            : payload;
        if (event.get('bot_id') != null || 'bot_message' == str(event.get('subtype'))) {
            out.ok = false;
            out.status = 'ignored_bot';
            out.message = 'Bot message ignored, so our own escalation post is never read back as a reply.';
            return out;
        }
        String threadTs = firstNotBlank(
            new List<String>{ str(event.get('thread_ts')), str(event.get('threadTs')), str(event.get('ts')) }
        );
        String replyText = firstNotBlank(new List<String>{ str(event.get('text')), str(event.get('replyText')) });
        String repliedBy = firstNotBlank(
            new List<String>{ str(event.get('repliedBy')), str(event.get('user_name')), str(event.get('user')) }
        );
        if (String.isBlank(threadTs) || String.isBlank(replyText)) {
            out.status = 'missing_fields';
            out.message = 'A reply needs the Slack thread ts and the reply text.';
            return out;
        }

        List<View_Escalation__c> rows = [
            SELECT Id, Escalation_Key__c, Status__c
            FROM View_Escalation__c
            WHERE Slack_Thread_Ts__c = :threadTs
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (rows.isEmpty()) {
            out.status = 'no_match';
            out.message = 'No escalation is waiting on that Slack thread.';
            return out;
        }

        ViewBuyerEscalation.Redaction redaction = ViewBuyerEscalation.redact(replyText);
        View_Escalation__c row = rows[0];
        row.Reply_Text__c = replyText;
        row.Buyer_Reply__c = redaction.buyerSafe;
        row.Internal_Note__c = redaction.internalOnly;
        row.Replied_By__c = repliedBy == null ? null : repliedBy.left(128);
        row.Replied_At__c = Datetime.now();
        row.Status__c = ViewBuyerEscalation.STATUS_ANSWERED;
        update row;

        out.ok = true;
        out.status = ViewBuyerEscalation.STATUS_ANSWERED;
        out.escalationKey = row.Escalation_Key__c;
        out.message = redaction.withheld == true
            ? 'Reply stored. It is held back from the buyer, who is told a seller replied and will follow up.'
            : 'Reply stored and the buyer-safe part is ready for the Buyer Desk.';
        return out;
    }

    static String str(Object value) {
        return value == null ? null : String.valueOf(value);
    }

    static String firstNotBlank(List<String> candidates) {
        for (String candidate : candidates) {
            if (String.isNotBlank(candidate)) {
                return candidate;
            }
        }
        return null;
    }
}
