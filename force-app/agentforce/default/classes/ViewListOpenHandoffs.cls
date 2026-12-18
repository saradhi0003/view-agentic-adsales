/**
 * list_open_handoffs for View_Sales_Assistant: seller sees open buyer handoffs on the first turn.
 *
 * No product code, quantity or line key is required. Optional accountKey / accountLabel / sellerEmail
 * filters narrow the list; blank filters return every open (New / Notified) handoff.
 *
 * Money: never prices. Seller reply / approval goes through ViewReplyToHandoff.
 */
public with sharing class ViewListOpenHandoffs {
    public static final Integer DEFAULT_LIMIT = 25;

    public class Req {
        @InvocableVariable(label='Account key' description='Optional. Filter open handoffs to one account key.')
        public String accountKey;
        @InvocableVariable(label='Account label' description='Optional. Filter by account name when the key is unknown.')
        public String accountLabel;
        @InvocableVariable(label='Seller email' description='Optional. Limit to handoffs routed to this seller.')
        public String sellerEmail;
        @InvocableVariable(label='Max rows' description='Cap the list. Defaults to 25.')
        public Integer maxRows;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public Integer openCount;
        @InvocableVariable(description='Newline list of open handoffs with Handoff Reference ID and status')
        public String handoffList;
        @InvocableVariable(description='Comma-separated Handoff Reference IDs')
        public String escalationKeys;
        @InvocableVariable public String summary;
    }

    @InvocableMethod(
        label='View List Open Handoffs'
        description='Lists open buyer-to-seller handoffs (New or Notified). No product code, quantity or line key required. Use on the first seller turn.'
        category='View'
    )
    public static List<Res> listOpen(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.found = false;
        res.openCount = 0;
        Integer cap = r != null && r.maxRows != null && r.maxRows > 0 ? Math.min(r.maxRows, 100) : DEFAULT_LIMIT;
        String accountKey = r == null || String.isBlank(r.accountKey) ? null : r.accountKey.trim();
        String accountLabel = r == null || String.isBlank(r.accountLabel) ? null : r.accountLabel.trim();
        String sellerEmail = r == null || String.isBlank(r.sellerEmail) ? null : r.sellerEmail.trim();

        String soql =
            'SELECT Escalation_Key__c, Status__c, Request_Type__c, Account_Key__c, Account_Label__c, ' +
            'Product_Code__c, Requested_Unit_Price__c, Requested_Quantity__c, Summary__c, Seller_Name__c, CreatedDate ' +
            'FROM View_Escalation__c WHERE Status__c IN (\'New\', \'Notified\')';
        if (accountKey != null) {
            soql += ' AND Account_Key__c = :accountKey';
        }
        if (accountLabel != null) {
            soql += ' AND Account_Label__c = :accountLabel';
        }
        if (sellerEmail != null) {
            soql += ' AND Seller_Email__c = :sellerEmail';
        }
        soql += ' ORDER BY CreatedDate DESC LIMIT :cap';
        List<View_Escalation__c> rows = Database.query(soql);

        if (rows.isEmpty()) {
            res.summary =
                'No open buyer handoffs' +
                (accountLabel != null ? ' for ' + accountLabel : (accountKey != null ? ' for account ' + accountKey : '')) +
                '. A handoff appears here after View Buyer Desk calls hand_to_seller.';
            res.handoffList = '';
            res.escalationKeys = '';
            return res;
        }

        res.found = true;
        res.openCount = rows.size();
        List<String> lines = new List<String>();
        List<String> keys = new List<String>();
        for (View_Escalation__c row : rows) {
            keys.add(row.Escalation_Key__c);
            lines.add(
                '- Handoff Reference ID ' +
                row.Escalation_Key__c +
                ' | status ' +
                row.Status__c +
                ' | ' +
                (String.isBlank(row.Account_Label__c) ? (String.isBlank(row.Account_Key__c) ? 'account unresolved' : row.Account_Key__c) : row.Account_Label__c) +
                ' | ' +
                (String.isBlank(row.Request_Type__c) ? 'Other' : row.Request_Type__c) +
                (String.isBlank(row.Product_Code__c) ? '' : ' | product ' + row.Product_Code__c) +
                (row.Requested_Unit_Price__c == null ? '' : ' | buyer asked ' + row.Requested_Unit_Price__c) +
                (String.isBlank(row.Summary__c) ? '' : ' | ' + truncate(row.Summary__c, 120))
            );
        }
        res.escalationKeys = String.join(keys, ', ');
        res.handoffList = String.join(lines, '\n');
        res.summary =
            'Open buyer handoffs: ' +
            res.openCount +
            '. Use reply_to_handoff with the Handoff Reference ID to approve or reply. Product code is not required to list these.\n' +
            res.handoffList;
        return res;
    }

    static String truncate(String value, Integer maxLen) {
        if (String.isBlank(value)) {
            return '';
        }
        String cleaned = value.replace('\n', ' ').trim();
        return cleaned.length() > maxLen ? cleaned.substring(0, maxLen) + '…' : cleaned;
    }
}
