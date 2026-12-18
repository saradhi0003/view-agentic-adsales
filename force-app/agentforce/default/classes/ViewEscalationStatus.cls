/**
 * escalation_status for View_Buyer_Desk: has a seller replied to this buyer's escalation yet?
 *
 * Access: the buyer id comes from the verified connector session, never from the buyer, and every
 * query is filtered by it. Without one, nothing is returned. A buyer can only ever see their own
 * escalations.
 *
 * Buyer safety: only the redacted Buyer_Reply__c is returned, re-checked here with
 * ViewBuyerEscalation.redact, and only the replier's first name. Internal notes, floors, playbooks
 * and other buyers never leave this class.
 */
public with sharing class ViewEscalationStatus {
    public static final String WAITING_MESSAGE = 'A View seller is reviewing this and will reply here.';
    public static final String WITHHELD_MESSAGE = 'Your View seller has replied and will follow up with you directly.';
    public static final String NOT_FOUND_MESSAGE = 'I do not have an open escalation for you. Tell me what you need and I will raise one.';
    public static final String NO_SESSION_MESSAGE = 'This session is not linked to a verified buyer, so I cannot look that up.';

    public class Req {
        @InvocableVariable(label='Buyer id' description='Set by the system from the verified session. Do not fill.')
        public String buyerId;
        @InvocableVariable(label='Escalation key' description='The key escalate_to_human returned. Leave empty for the latest one.')
        public String escalationKey;
        @InvocableVariable(label='Account key' description='Optional filter when the buyer acts for several accounts.')
        public String accountKey;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String escalationKey;
        @InvocableVariable(description='New, Notified, Answered or Closed') public String status;
        @InvocableVariable public Boolean answered;
        @InvocableVariable public String requestType;
        @InvocableVariable(description='Buyer-safe reply text, or empty when it is held back') public String replyText;
        @InvocableVariable(description='Replier first name only') public String repliedByFirstName;
        @InvocableVariable public Datetime repliedAt;
        @InvocableVariable(description='The sentence to say to the buyer') public String buyerMessage;
    }

    @InvocableMethod(
        label='View Escalation Status'
        description='Buyer-safe status of this buyer escalation, with the redacted seller reply once there is one. Scoped to the verified buyer id.'
        category='View'
    )
    public static List<Res> status(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.found = false;
        res.answered = false;
        if (r == null || String.isBlank(r.buyerId)) {
            res.buyerMessage = NO_SESSION_MESSAGE;
            return res;
        }
        String buyerId = r.buyerId;
        String key = String.isBlank(r.escalationKey) ? null : r.escalationKey;
        String accountKey = String.isBlank(r.accountKey) ? null : r.accountKey;
        // Bind variables only; the filter names are fixed in code, so there is nothing to inject.
        String soql =
            'SELECT Escalation_Key__c, Status__c, Request_Type__c, Buyer_Reply__c, Replied_By__c, Replied_At__c, Account_Key__c' +
            ' FROM View_Escalation__c WHERE Buyer_Id__c = :buyerId';
        if (key != null) {
            soql += ' AND Escalation_Key__c = :key';
        }
        if (accountKey != null) {
            soql += ' AND Account_Key__c = :accountKey';
        }
        soql += ' ORDER BY CreatedDate DESC LIMIT 1';
        List<View_Escalation__c> rows = Database.query(soql);
        if (rows.isEmpty()) {
            res.buyerMessage = NOT_FOUND_MESSAGE;
            return res;
        }
        View_Escalation__c row = rows[0];
        res.found = true;
        res.escalationKey = row.Escalation_Key__c;
        res.status = row.Status__c;
        res.requestType = row.Request_Type__c;
        res.repliedAt = row.Replied_At__c;
        res.answered =
            row.Status__c == ViewBuyerEscalation.STATUS_ANSWERED ||
            row.Status__c == ViewBuyerEscalation.STATUS_SELLER_APPROVED;
        if (!res.answered) {
            res.buyerMessage = WAITING_MESSAGE + ' Handoff Reference ID: ' + res.escalationKey + '.';
            return res;
        }
        res.repliedByFirstName = ViewBuyerEscalation.firstName(row.Replied_By__c);
        // Second pass over the stored buyer-safe copy: a reply is only relayed if it still reads clean.
        ViewBuyerEscalation.Redaction check = ViewBuyerEscalation.redact(row.Buyer_Reply__c);
        if (check.withheld == true || String.isBlank(check.buyerSafe)) {
            res.buyerMessage = WITHHELD_MESSAGE;
            return res;
        }
        res.replyText = check.buyerSafe;
        res.buyerMessage = (String.isBlank(res.repliedByFirstName) ? 'Your View seller' : res.repliedByFirstName) + ' says: ' + check.buyerSafe;
        return res;
    }
}
