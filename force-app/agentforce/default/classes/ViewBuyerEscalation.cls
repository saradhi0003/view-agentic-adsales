/**
 * escalate_to_human for View_Buyer_Desk: hand a buyer request to the account's seller or CSM.
 *
 * Order matters: the seller and CSM are resolved from the read-only view-rc streams in Data 360
 * (Account_ViewRC, User_ViewRC) through ViewEngineData, the Slack post goes out, and only then is the
 * View_Escalation__c row inserted. Apex cannot call out after DML, so the callout runs first for the
 * whole batch and a failed post still leaves a logged escalation.
 *
 * Buyer safety: the return is one fixed sentence plus, at most, the seller's first name. Floors,
 * playbooks, internal notes, other buyers and other accounts never leave this class.
 * Money: nothing is priced here. The requested price is stored exactly as the buyer stated it.
 */
public with sharing class ViewBuyerEscalation {
    public static final String BUYER_MESSAGE = 'A View seller is reviewing this and will reply here.';
    public static final String STATUS_NEW = 'New';
    public static final String STATUS_NOTIFIED = 'Notified';
    public static final String STATUS_ANSWERED = 'Answered';
    public static final String STATUS_SELLER_APPROVED = 'Seller Approved';
    public static final String TYPE_OTHER = 'Other';

    /** Buyer-facing sentence that always includes the Handoff Reference ID when a key exists. */
    public static String buyerMessageWithHandoff(String escalationKey) {
        if (String.isBlank(escalationKey)) {
            return BUYER_MESSAGE;
        }
        return BUYER_MESSAGE + ' Handoff Reference ID: ' + escalationKey + '.';
    }

    /** Buyer-visible reply is held back when any of these show up in it. */
    static final List<String> NEVER_TO_BUYER = new List<String>{
        'floor', 'walk away', 'walk-away', 'margin', 'playbook', 'internal note', 'other buyer', 'guardrail'
    };

    static final Map<String, String> REQUEST_TYPES = new Map<String, String>{
        'below floor' => 'Below floor',
        'below_floor' => 'Below floor',
        'under floor' => 'Below floor',
        'off rate card' => 'Off rate card',
        'off_rate_card' => 'Off rate card',
        'not on rate card' => 'Off rate card',
        'custom package' => 'Custom package',
        'custom_package' => 'Custom package',
        'bundle' => 'Custom package',
        'delivery complaint' => 'Delivery complaint',
        'delivery_complaint' => 'Delivery complaint',
        'delivery' => 'Delivery complaint',
        'pacing' => 'Delivery complaint',
        'creative complaint' => 'Creative complaint',
        'creative_complaint' => 'Creative complaint',
        'creative' => 'Creative complaint',
        'asked for a person' => 'Asked for a person',
        'asked_for_a_person' => 'Asked for a person',
        'human' => 'Asked for a person',
        'person' => 'Asked for a person',
        'seller' => 'Asked for a person'
    };

    public class Req {
        @InvocableVariable(required=true label='Why this needs a person' description='below floor, off rate card, custom package, delivery complaint, creative complaint or asked for a person')
        public String requestType;
        @InvocableVariable(required=true label='Buyer request in one or two sentences' description='What the buyer asked for, in their words. No internal notes.')
        public String summary;
        @InvocableVariable(label='Account key' description='Verified account id from the session, as returned by buyer_quote. Never a buyer claim.')
        public String accountKey;
        @InvocableVariable(label='Account label') public String accountLabel;
        @InvocableVariable(label='Buyer id' description='Set by the system from the verified session. Do not fill.')
        public String buyerId;
        @InvocableVariable(label='Session key' description='Set by the system. Do not fill.')
        public String sessionKey;
        @InvocableVariable(label='Product code') public String productCode;
        @InvocableVariable(label='Requested unit price' description='The price the buyer asked for, exactly as they said it. Not a View price.')
        public Decimal requestedUnitPrice;
        @InvocableVariable(label='Requested quantity' description='Impressions or days the buyer asked for.')
        public Decimal requestedQuantity;
        @InvocableVariable(label='Slack channel override' description='Optional. Leave empty to use the View escalation channel.')
        public String channel;
    }

    public class Res {
        @InvocableVariable public Boolean escalated;
        @InvocableVariable(description='Pass this back to escalation_status to check for a reply') public String escalationKey;
        @InvocableVariable public String recordId;
        @InvocableVariable public String status;
        @InvocableVariable public Boolean slackPosted;
        @InvocableVariable public String slackChannel;
        @InvocableVariable(description='The only sentence to say to the buyer') public String buyerMessage;
        @InvocableVariable(description='Seller first name; buyers never get more than this') public String sellerFirstName;
        @InvocableVariable(description='Internal only. Do not read this out to the buyer.') public String internalNote;
    }

    class People {
        String accountName;
        String sellerName;
        String sellerEmail;
        String csmName;
        String csmEmail;
    }

    @InvocableMethod(
        label='View Escalate To Human'
        description='Hands a buyer request to the account seller or CSM in Slack and logs it. Returns one buyer-safe sentence. Never prices anything.'
        category='View'
    )
    public static List<Res> escalate(List<Req> reqs) {
        List<Res> out = new List<Res>();
        List<View_Escalation__c> rows = new List<View_Escalation__c>();
        List<Integer> rowIndexes = new List<Integer>();

        // Whole batch resolved in a fixed number of queries, before the loop: the Data 360 reads used
        // to run per request, which is a query inside a loop.
        Map<String, People> peopleByRequest = resolveBatch(reqs);

        // Callouts first: Apex cannot call out once this transaction has done DML.
        for (Req r : reqs) {
            Res res = new Res();
            res.escalated = false;
            res.slackPosted = false;
            res.buyerMessage = BUYER_MESSAGE;
            out.add(res);
            if (r == null || String.isBlank(r.summary)) {
                res.status = 'not_escalated';
                res.buyerMessage = 'Tell me in one line what you need and I will bring in a View seller.';
                res.internalNote = 'No summary supplied, so nothing was escalated or posted.';
                continue;
            }
            People people = peopleByRequest.get(requestKey(r.accountKey, r.accountLabel));
            if (people == null) {
                people = new People();
            }
            res.sellerFirstName = firstName(people.sellerName);
            String key = newEscalationKey();
            ViewSlackClient.PostResult post = ViewSlackClient.post(
                ViewSlackClient.channelOrDefault(r.channel),
                slackText(key, r, people)
            );
            res.escalationKey = key;
            res.buyerMessage = buyerMessageWithHandoff(key);
            res.slackPosted = post.posted;
            res.slackChannel = post.channel;
            res.status = post.posted == true ? STATUS_NOTIFIED : STATUS_NEW;
            res.internalNote = post.posted == true
                ? 'Posted to ' + post.channel + ' in workspace ' + ViewSlackClient.workspaceId() + '.'
                : 'Slack post failed (' + post.error + '). The escalation is logged; tell the seller another way until the Slack connection is in place.';
            rows.add(toRow(key, r, people, post, res.status));
            rowIndexes.add(out.size() - 1);
        }

        if (!rows.isEmpty()) {
            insert rows;
            for (Integer i = 0; i < rows.size(); i++) {
                Res res = out[rowIndexes[i]];
                res.recordId = rows[i].Id;
                res.escalated = true;
            }
        }
        return out;
    }

    /** Single-request entry point for callers and tests. */
    public static Res one(Req r) {
        return escalate(new List<Req>{ r })[0];
    }

    static View_Escalation__c toRow(String key, Req r, People people, ViewSlackClient.PostResult post, String status) {
        return new View_Escalation__c(
            Escalation_Key__c = key,
            Account_Key__c = trim(r.accountKey, 80),
            Account_Label__c = trim(people.accountName == null ? r.accountLabel : people.accountName, 255),
            Buyer_Id__c = trim(r.buyerId, 128),
            Session_Key__c = trim(r.sessionKey, 128),
            Product_Code__c = trim(r.productCode, 80),
            Request_Type__c = normalizeType(r.requestType),
            Requested_Unit_Price__c = r.requestedUnitPrice,
            Requested_Quantity__c = r.requestedQuantity,
            Summary__c = r.summary,
            Status__c = status,
            Slack_Channel__c = trim(post.channel, 120),
            Slack_Thread_Ts__c = trim(post.threadTs, 64),
            Slack_Posted__c = post.posted == true,
            Slack_Error__c = trim(post.error, 255),
            Seller_Name__c = trim(people.sellerName, 121),
            Seller_Email__c = trim(people.sellerEmail, 128),
            CSM_Name__c = trim(people.csmName, 121),
            CSM_Email__c = trim(people.csmEmail, 128)
        );
    }

    /** Cache key for one request's account, matching the key-then-label precedence of resolveBatch. */
    static String requestKey(String accountKey, String accountLabel) {
        return (accountKey == null ? '' : accountKey.toLowerCase())
            + '|'
            + (accountLabel == null ? '' : accountLabel.toLowerCase());
    }

    /**
     * Owner and CSM for every request in the batch, from the read-only view-rc streams. Two bulk reads
     * of Account_ViewRC (by id, then by name for the requests the id missed) and one of User_ViewRC,
     * whatever the batch size, so no query runs inside the escalate loop. Nothing is written to CRM.
     */
    static Map<String, People> resolveBatch(List<Req> reqs) {
        Map<String, People> byRequest = new Map<String, People>();
        Set<String> accountKeys = new Set<String>();
        Set<String> accountLabels = new Set<String>();
        for (Req r : reqs) {
            if (r == null || String.isBlank(r.summary)) {
                continue;
            }
            if (String.isNotBlank(r.accountKey)) {
                accountKeys.add(r.accountKey);
            }
            if (String.isNotBlank(r.accountLabel)) {
                accountLabels.add(r.accountLabel);
            }
        }
        if (accountKeys.isEmpty() && accountLabels.isEmpty()) {
            return byRequest;
        }

        List<String> accountColumns = new List<String>{ 'Id__c', 'Name__c', 'OwnerId__c', 'CSM_c__c' };
        Map<String, ViewEngineData.Row> accountById = new Map<String, ViewEngineData.Row>();
        for (ViewEngineData.Row a : ViewEngineData.fetchIn(
            ViewEngineData.ACCOUNT_STREAM,
            accountColumns,
            'Id__c',
            accountKeys,
            accountKeys.size() + 1
        )) {
            String id = a.str('Id__c');
            if (String.isNotBlank(id)) {
                accountById.put(id.toLowerCase(), a);
            }
        }
        Map<String, ViewEngineData.Row> accountByName = new Map<String, ViewEngineData.Row>();
        if (!accountLabels.isEmpty()) {
            for (ViewEngineData.Row a : ViewEngineData.fetchIn(
                ViewEngineData.ACCOUNT_STREAM,
                accountColumns,
                'Name__c',
                accountLabels,
                accountLabels.size() + 1
            )) {
                String name = a.str('Name__c');
                if (String.isNotBlank(name)) {
                    accountByName.put(name.toLowerCase(), a);
                }
            }
        }

        // Every owner and CSM the matched accounts point at, in one read of User_ViewRC.
        Set<String> userIds = new Set<String>();
        for (ViewEngineData.Row a : accountById.values()) {
            addUserIds(userIds, a);
        }
        for (ViewEngineData.Row a : accountByName.values()) {
            addUserIds(userIds, a);
        }
        Map<String, ViewEngineData.Row> userById = new Map<String, ViewEngineData.Row>();
        for (ViewEngineData.Row u : ViewEngineData.fetchIn(
            ViewEngineData.USER_STREAM,
            new List<String>{ 'Id__c', 'Name__c', 'Email__c' },
            'Id__c',
            userIds,
            userIds.size() + 1
        )) {
            String id = u.str('Id__c');
            if (String.isNotBlank(id)) {
                userById.put(id.toLowerCase(), u);
            }
        }

        for (Req r : reqs) {
            if (r == null || String.isBlank(r.summary)) {
                continue;
            }
            String key = requestKey(r.accountKey, r.accountLabel);
            if (byRequest.containsKey(key)) {
                continue;
            }
            // Same precedence as before: the verified account key wins, the label is only a fallback.
            ViewEngineData.Row account = String.isNotBlank(r.accountKey)
                ? accountById.get(r.accountKey.toLowerCase())
                : null;
            if (account == null && String.isNotBlank(r.accountLabel)) {
                account = accountByName.get(r.accountLabel.toLowerCase());
            }
            byRequest.put(key, toPeople(account, userById));
        }
        return byRequest;
    }

    static void addUserIds(Set<String> userIds, ViewEngineData.Row account) {
        String ownerId = account.str('OwnerId__c');
        String csmId = account.str('CSM_c__c');
        if (String.isNotBlank(ownerId)) {
            userIds.add(ownerId);
        }
        if (String.isNotBlank(csmId)) {
            userIds.add(csmId);
        }
    }

    static People toPeople(ViewEngineData.Row account, Map<String, ViewEngineData.Row> userById) {
        People people = new People();
        if (account == null) {
            return people;
        }
        people.accountName = account.str('Name__c');
        String ownerId = account.str('OwnerId__c');
        String csmId = account.str('CSM_c__c');
        if (String.isNotBlank(ownerId)) {
            ViewEngineData.Row u = userById.get(ownerId.toLowerCase());
            if (u != null) {
                people.sellerName = u.str('Name__c');
                people.sellerEmail = u.str('Email__c');
            }
        }
        if (String.isNotBlank(csmId)) {
            ViewEngineData.Row u = userById.get(csmId.toLowerCase());
            if (u != null) {
                people.csmName = u.str('Name__c');
                people.csmEmail = u.str('Email__c');
            }
        }
        return people;
    }

    /** Internal Slack text. Covered through the callout mock, which sees this body. */
    static String slackText(String key, Req r, People people) {
        List<String> lines = new List<String>();
        lines.add('*Buyer escalation* ' + key + ' from the View Buyer Desk');
        lines.add(
            'Account: ' +
            (String.isNotBlank(people.accountName) ? people.accountName : (String.isNotBlank(r.accountLabel) ? r.accountLabel : 'not resolved')) +
            (String.isBlank(r.accountKey) ? '' : ' (' + r.accountKey + ')')
        );
        lines.add('Request: ' + normalizeType(r.requestType));
        if (r.requestedUnitPrice != null || r.requestedQuantity != null || String.isNotBlank(r.productCode)) {
            lines.add(
                'Buyer asked for: ' +
                (String.isBlank(r.productCode) ? 'unnamed product' : r.productCode) +
                (r.requestedQuantity == null ? '' : ' x ' + r.requestedQuantity) +
                (r.requestedUnitPrice == null ? '' : ' at ' + r.requestedUnitPrice + ' per unit, as the buyer stated it')
            );
        }
        lines.add('Summary: ' + r.summary);
        if (String.isNotBlank(people.sellerName) || String.isNotBlank(people.csmName)) {
            lines.add(
                'Owner: ' +
                (String.isBlank(people.sellerName) ? 'not resolved' : people.sellerName + (String.isBlank(people.sellerEmail) ? '' : ' <' + people.sellerEmail + '>')) +
                ' | CSM: ' +
                (String.isBlank(people.csmName) ? 'not resolved' : people.csmName + (String.isBlank(people.csmEmail) ? '' : ' <' + people.csmEmail + '>'))
            );
        } else {
            lines.add('Owner and CSM could not be resolved from Data 360, so this went to the escalation channel.');
        }
        lines.add('No price has been offered to the buyer. Any number you confirm has to come from price_lines.');
        lines.add(ViewSlackClient.REPLY_INSTRUCTION);
        return String.join(lines, '\n');
    }

    /** What the buyer may see of a seller reply, and what has to stay inside. */
    public class Redaction {
        public String buyerSafe;
        public String internalOnly;
        public Boolean withheld;
    }

    /**
     * Splits a Slack reply into the part the buyer may read and the part that stays internal.
     * Lines starting with "internal:" are internal. If what is left mentions a floor, a margin, a
     * playbook or another buyer, the whole reply is withheld and the buyer is told a seller replied.
     */
    public static Redaction redact(String raw) {
        Redaction out = new Redaction();
        out.withheld = false;
        if (String.isBlank(raw)) {
            out.withheld = true;
            out.internalOnly = raw;
            return out;
        }
        List<String> buyerLines = new List<String>();
        List<String> internalLines = new List<String>();
        for (String line : raw.split('\n')) {
            if (line.trim().toLowerCase().startsWith(ViewSlackClient.INTERNAL_MARKER)) {
                internalLines.add(line.trim().substring(ViewSlackClient.INTERNAL_MARKER.length()).trim());
            } else {
                buyerLines.add(line);
            }
        }
        String candidate = String.join(buyerLines, '\n').trim();
        out.internalOnly = internalLines.isEmpty() ? null : String.join(internalLines, '\n');
        if (String.isBlank(candidate)) {
            out.withheld = true;
            return out;
        }
        String lowered = candidate.toLowerCase();
        for (String banned : NEVER_TO_BUYER) {
            if (lowered.contains(banned)) {
                out.withheld = true;
                out.internalOnly = (out.internalOnly == null ? '' : out.internalOnly + '\n') +
                    'Held back from the buyer (mentions "' + banned + '"): ' + candidate;
                return out;
            }
        }
        out.buyerSafe = candidate;
        return out;
    }

    public static String normalizeType(String raw) {
        if (String.isBlank(raw)) {
            return TYPE_OTHER;
        }
        String key = raw.trim().toLowerCase();
        if (REQUEST_TYPES.containsKey(key)) {
            return REQUEST_TYPES.get(key);
        }
        for (String candidate : REQUEST_TYPES.keySet()) {
            if (key.contains(candidate)) {
                return REQUEST_TYPES.get(candidate);
            }
        }
        return TYPE_OTHER;
    }

    public static String firstName(String fullName) {
        if (String.isBlank(fullName)) {
            return null;
        }
        return fullName.trim().split(' ')[0];
    }

    static String newEscalationKey() {
        return 'ESC-' +
            Datetime.now().format('yyyyMMddHHmmss') +
            '-' +
            EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 6);
    }

    static String trim(String value, Integer max) {
        if (String.isBlank(value)) {
            return null;
        }
        return value.length() > max ? value.substring(0, max) : value;
    }
}
