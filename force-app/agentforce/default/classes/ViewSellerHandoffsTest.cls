/**
 * Seller-side handoff list and reply: ViewListOpenHandoffs + ViewReplyToHandoff, and the buyer
 * check_seller_reply path once a seller approves.
 */
@IsTest
private class ViewSellerHandoffsTest {
    static View_Escalation__c openHandoff(String key, String accountLabel) {
        return new View_Escalation__c(
            Escalation_Key__c = key,
            Account_Key__c = 'A_ACURA',
            Account_Label__c = accountLabel,
            Buyer_Id__c = 'BUYER-ACURA',
            Request_Type__c = 'Custom package',
            Summary__c = 'Buyer asked for a custom CTV package at $20 CPM.',
            Status__c = ViewBuyerEscalation.STATUS_NOTIFIED,
            Product_Code__c = null
        );
    }

    @IsTest
    static void listOpenHandoffsNeedsNoProductCode() {
        insert new List<View_Escalation__c>{
            openHandoff('ESC-OPEN-1', 'Holding Company Acura'),
            openHandoff('ESC-OPEN-2', 'Holding Company Acura')
        };
        View_Escalation__c answered = openHandoff('ESC-DONE', 'Holding Company Acura');
        answered.Status__c = ViewBuyerEscalation.STATUS_ANSWERED;
        insert answered;

        ViewListOpenHandoffs.Req r = new ViewListOpenHandoffs.Req();
        r.accountLabel = 'Holding Company Acura';
        ViewListOpenHandoffs.Res res = ViewListOpenHandoffs.one(r);

        System.assertEquals(true, res.found);
        System.assertEquals(2, res.openCount);
        System.assert(res.handoffList.contains('ESC-OPEN-1'), res.handoffList);
        System.assert(res.handoffList.contains('ESC-OPEN-2'), res.handoffList);
        System.assert(!res.handoffList.contains('ESC-DONE'), 'answered handoffs stay out of the open list');
        System.assert(res.summary.contains('Handoff Reference ID'), res.summary);
        System.assert(!res.summary.contains('reply_to_handoff'), res.summary);

        ViewListOpenHandoffs.Res empty = ViewListOpenHandoffs.listOpen(
            new List<ViewListOpenHandoffs.Req>{ new ViewListOpenHandoffs.Req() }
        )[0];
        System.assertEquals(true, empty.found);
        System.assert(empty.openCount >= 2);
    }

    @IsTest
    static void replyApprovesHandoffForBuyerCheck() {
        insert openHandoff('ESC-REPLY-1', 'Holding Company Acura');

        ViewReplyToHandoff.Req r = new ViewReplyToHandoff.Req();
        r.escalationKey = 'ESC-REPLY-1';
        r.replyText = 'We can structure a custom package; I will send options tomorrow.';
        r.approve = true;
        r.repliedBy = 'Alex Seller';
        ViewReplyToHandoff.Res res = ViewReplyToHandoff.one(r);

        System.assertEquals(true, res.ok);
        System.assertEquals(ViewBuyerEscalation.STATUS_SELLER_APPROVED, res.status);
        System.assertEquals(false, res.withheld);
        System.assert(res.summary.contains('Seller Approved'), res.summary);
        System.assert(res.summary.contains('handoff status'), res.summary);
        System.assert(!res.summary.contains('check_seller_reply'), res.summary);

        View_Escalation__c row = [
            SELECT Status__c, Buyer_Reply__c, Replied_By__c
            FROM View_Escalation__c
            WHERE Escalation_Key__c = 'ESC-REPLY-1'
        ];
        System.assertEquals(ViewBuyerEscalation.STATUS_SELLER_APPROVED, row.Status__c);
        System.assert(row.Buyer_Reply__c.contains('custom package'));

        ViewEscalationStatus.Req statusReq = new ViewEscalationStatus.Req();
        statusReq.buyerId = 'BUYER-ACURA';
        statusReq.escalationKey = 'ESC-REPLY-1';
        ViewEscalationStatus.Res status = ViewEscalationStatus.one(statusReq);
        System.assertEquals(true, status.found);
        System.assertEquals(true, status.answered);
        System.assert(status.buyerMessage.contains('Alex'), status.buyerMessage);
    }

    @IsTest
    static void replyRequiresKeyAndWithholdsInternalLanguage() {
        System.assertEquals(false, ViewReplyToHandoff.one(null).ok);
        ViewReplyToHandoff.Req missing = new ViewReplyToHandoff.Req();
        System.assert(ViewReplyToHandoff.one(missing).summary.contains('Handoff Reference ID'));

        insert openHandoff('ESC-HOLD', 'Holding Company Acura');
        ViewReplyToHandoff.Req r = new ViewReplyToHandoff.Req();
        r.escalationKey = 'ESC-HOLD';
        r.replyText = 'We can help.\ninternal: floor is 33.60';
        r.approve = false;
        ViewReplyToHandoff.Res res = ViewReplyToHandoff.reply(new List<ViewReplyToHandoff.Req>{ r })[0];
        System.assertEquals(true, res.ok);
        System.assertEquals(ViewBuyerEscalation.STATUS_ANSWERED, res.status);
        System.assertEquals(false, res.withheld, 'internal: lines are stripped; remaining text is buyer-safe');
        System.assertEquals('We can help.', res.buyerSafeReply);

        ViewReplyToHandoff.Req banned = new ViewReplyToHandoff.Req();
        banned.escalationKey = 'ESC-HOLD';
        banned.replyText = 'Our floor is too low to accept.';
        ViewReplyToHandoff.Res held = ViewReplyToHandoff.one(banned);
        System.assertEquals(true, held.ok);
        System.assertEquals(true, held.withheld);
    }
}
