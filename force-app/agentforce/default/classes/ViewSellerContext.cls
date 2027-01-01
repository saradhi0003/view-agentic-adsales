/**
 * Seller context for one account, read only from Data 360 (REDACTED_EMPLOYER CRM connector data lake objects).
 * No CRM records are copied into this org. Dynamic SOQL so a missing stream degrades to "not found".
 */
public with sharing class ViewSellerContext {
    public class Req {
        @InvocableVariable(required=true label='Account name or Id')
        public String accountKey;
    }
    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String accountName;
        @InvocableVariable public String ownerName;
        @InvocableVariable public String ownerEmail;
        @InvocableVariable public String csmName;
        @InvocableVariable public String playbookStyle;
        @InvocableVariable public Decimal openingDiscountPct;
        @InvocableVariable public Decimal maxConcessionPerRoundPct;
        @InvocableVariable public Decimal maxDiscountPct;
        @InvocableVariable public Decimal walkAwayCpm;
        @InvocableVariable public String tone;
        @InvocableVariable public String preferredBundles;
        @InvocableVariable public String lastRounds;
        @InvocableVariable public String summary;
    }

    @InvocableMethod(label='View Get Seller Context' description='Returns the account owner (seller), CSM, the seller active playbook and the last negotiation rounds for an account, from Data 360.' category='View')
    public static List<Res> getContext(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) { out.add(one(r.accountKey)); }
        return out;
    }

    static List<SObject> q(String soql) {
        try { return Database.query(soql); } catch (Exception e) { return new List<SObject>(); }
    }
    static String s(SObject o, String f) { try { Object v = o.get(f); return v == null ? null : String.valueOf(v); } catch (Exception e) { return null; } }
    static Decimal d(SObject o, String f) { try { Object v = o.get(f); return v == null ? null : Decimal.valueOf(String.valueOf(v)); } catch (Exception e) { return null; } }

    public static Res one(String key) {
        return one(key, ViewAccessScope.resolve(ViewAccessScope.MODE_SELLER, null));
    }

    public static Res one(String key, ViewAccessScope.Scope scope) {
        Res res = new Res();
        res.found = false;
        String k = String.escapeSingleQuotes(key == null ? '' : key.trim());
        List<SObject> accts = q('SELECT Id__c, Name__c, OwnerId__c FROM Account_ViewRC__dll WHERE Id__c = \'' + k + '\' OR Name__c LIKE \'%' + k + '%\' LIMIT 1');
        if (accts.isEmpty()) { res.summary = 'No account matching "' + key + '" in Data 360.'; return res; }
        SObject a = accts[0];
        String ownerId = s(a, 'OwnerId__c');
        String csmId = null;
        for (SObject x : q('SELECT CSM_c__c FROM Account_ViewRC__dll WHERE Id__c = \'' + s(a, 'Id__c') + '\' LIMIT 1')) { csmId = s(x, 'CSM_c__c'); }
        if (scope != null && !scope.buyerSafe) {
            ViewAccessScope.AccountCheck chk = ViewAccessScope.canAccessAccount(scope, s(a, 'Id__c'), ownerId, csmId);
            if (!chk.allowed) {
                res.summary = 'Access denied: ' + chk.reason;
                return res;
            }
        }
        res.found = true;
        res.accountName = s(a, 'Name__c');
        Map<String, SObject> users = new Map<String, SObject>();
        for (SObject u : q('SELECT Id__c, Name__c, Email__c FROM User_ViewRC__dll WHERE Id__c IN (\'' + ownerId + '\', \'' + csmId + '\')')) { users.put(s(u, 'Id__c'), u); }
        if (users.containsKey(ownerId)) { res.ownerName = s(users.get(ownerId), 'Name__c'); res.ownerEmail = s(users.get(ownerId), 'Email__c'); }
        if (csmId != null && users.containsKey(csmId)) { res.csmName = s(users.get(csmId), 'Name__c'); }
        List<SObject> pbs = q('SELECT Style_c__c, Opening_Discount_Pct_c__c, Max_Concession_Per_Round_Pct_c__c, Max_Discount_Pct_c__c, Walk_Away_CPM_c__c, Tone_c__c, Preferred_Bundles_c__c FROM Seller_Playbook_c_ViewRC__dll WHERE User_c__c = \'' + ownerId + '\' AND Role_c__c = \'Seller\' AND Active_c__c = \'true\' LIMIT 1');
        if (!pbs.isEmpty()) {
            SObject p = pbs[0];
            res.playbookStyle = s(p, 'Style_c__c');
            res.openingDiscountPct = d(p, 'Opening_Discount_Pct_c__c');
            res.maxConcessionPerRoundPct = d(p, 'Max_Concession_Per_Round_Pct_c__c');
            res.maxDiscountPct = d(p, 'Max_Discount_Pct_c__c');
            res.walkAwayCpm = d(p, 'Walk_Away_CPM_c__c');
            res.tone = s(p, 'Tone_c__c');
            res.preferredBundles = s(p, 'Preferred_Bundles_c__c');
        }
        List<String> rounds = new List<String>();
        for (Agent_Run_Log__c l : [SELECT Outcome__c, Input__c, CreatedDate FROM Agent_Run_Log__c WHERE Topic__c = 'Negotiation' ORDER BY CreatedDate DESC LIMIT 200]) {
            if (rounds.size() < 3 && l.Input__c != null && res.accountName != null && l.Input__c.containsIgnoreCase(res.accountName)) {
                rounds.add(l.CreatedDate.date().format() + ': ' + l.Outcome__c);
            }
        }
        res.lastRounds = rounds.isEmpty() ? 'none logged' : String.join(rounds, '; ');
        res.summary = 'Account ' + res.accountName + ', seller ' + res.ownerName + (res.csmName == null ? '' : ', CSM ' + res.csmName)
            + (res.playbookStyle == null ? ', no active playbook (use company defaults)' : ', playbook ' + res.playbookStyle + ': open at ' + res.openingDiscountPct + '% off, concede up to ' + res.maxConcessionPerRoundPct + '% per round, max ' + res.maxDiscountPct + '% off, walk away below $' + res.walkAwayCpm + ' CPM, tone: ' + res.tone + ', offer: ' + res.preferredBundles)
            + '. Last rounds: ' + res.lastRounds + '.';
        return res;
    }
}
