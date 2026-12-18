/**
 * reply_to_handoff for View_Sales_Assistant: seller approves or replies to a buyer handoff in-agent.
 *
 * Stores the redacted buyer-safe reply on View_Escalation__c so View Buyer Desk check_seller_reply
 * can relay it. Uses the same redaction rules as Slack reply capture (ViewEscalationReply).
 *
 * Money: never prices. Any confirmed number the seller wants the buyer to hear must already come from
 * price_lines and be written into the reply text by the seller.
 */
public with sharing class ViewReplyToHandoff {
    public class Req {
        @InvocableVariable(required=true label='Handoff Reference ID' description='Escalation key from list_open_handoffs or hand_to_seller, e.g. ESC-...')
        public String escalationKey;
        @InvocableVariable(required=true label='Reply to the buyer' description='Buyer-safe reply. No floors, margins, playbooks or other buyers.')
        public String replyText;
        @InvocableVariable(label='Approve' description='True marks status Seller Approved; false marks Answered. Defaults to true when blank.')
        public Boolean approve;
        @InvocableVariable(label='Replied by' description='Seller display name. Defaults to the running user.')
        public String repliedBy;
    }

    public class Res {
        @InvocableVariable public Boolean ok;
        @InvocableVariable public String escalationKey;
        @InvocableVariable public String status;
        @InvocableVariable public Boolean withheld;
        @InvocableVariable public String buyerSafeReply;
        @InvocableVariable public String summary;
    }

    @InvocableMethod(
        label='View Reply To Handoff'
        description='Seller approves or replies to an open buyer handoff. Updates the escalation so check_seller_reply on View Buyer Desk sees the live reply.'
        category='View'
    )
    public static List<Res> reply(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.ok = false;
        res.withheld = false;
        if (r == null || String.isBlank(r.escalationKey)) {
            res.summary = 'Name the Handoff Reference ID from list_open_handoffs.';
            return res;
        }
        if (String.isBlank(r.replyText)) {
            res.escalationKey = r.escalationKey;
            res.summary = 'Add a buyer-safe reply before approving the handoff.';
            return res;
        }

        List<View_Escalation__c> rows = [
            SELECT Id, Escalation_Key__c, Status__c
            FROM View_Escalation__c
            WHERE Escalation_Key__c = :r.escalationKey.trim()
            LIMIT 1
        ];
        if (rows.isEmpty()) {
            res.escalationKey = r.escalationKey;
            res.summary = 'No handoff found for Handoff Reference ID ' + r.escalationKey + '.';
            return res;
        }

        ViewBuyerEscalation.Redaction redaction = ViewBuyerEscalation.redact(r.replyText);
        View_Escalation__c row = rows[0];
        Boolean markApproved = r.approve == null ? true : r.approve;
        String status = markApproved
            ? ViewBuyerEscalation.STATUS_SELLER_APPROVED
            : ViewBuyerEscalation.STATUS_ANSWERED;
        String repliedBy = String.isNotBlank(r.repliedBy)
            ? r.repliedBy.trim()
            : UserInfo.getName();

        row.Reply_Text__c = r.replyText;
        row.Buyer_Reply__c = redaction.buyerSafe;
        row.Internal_Note__c = redaction.internalOnly;
        row.Replied_By__c = repliedBy == null ? null : repliedBy.left(128);
        row.Replied_At__c = Datetime.now();
        row.Status__c = status;
        update row;

        res.ok = true;
        res.escalationKey = row.Escalation_Key__c;
        res.status = status;
        res.withheld = redaction.withheld == true;
        res.buyerSafeReply = redaction.buyerSafe;
        res.summary = redaction.withheld == true
            ? 'Handoff ' +
              row.Escalation_Key__c +
              ' marked ' +
              status +
              '. The reply is held back from the buyer; they will be told a seller replied and will follow up.'
            : 'Handoff ' +
              row.Escalation_Key__c +
              ' marked ' +
              status +
              '. View Buyer Desk check_seller_reply will now return the seller reply.';
        return res;
    }
}
