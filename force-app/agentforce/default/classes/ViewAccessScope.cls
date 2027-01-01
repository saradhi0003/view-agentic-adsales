/**
 * Row-level access for Data 360 reads and semantic answers. Enforced in code, not prompt-only.
 */
public with sharing class ViewAccessScope {
    public static final String MODE_SELLER = 'seller';
    public static final String MODE_CSM = 'csm';
    public static final String MODE_MANAGER = 'manager';
    public static final String MODE_BUYER = 'buyer';
    public static final String MODE_SYSTEM = 'system';

    public class Scope {
        @InvocableVariable public String mode;
        @InvocableVariable public Boolean buyerSafe;
        @InvocableVariable public String runningUserEmail;
        @InvocableVariable public String data360UserId;
        @InvocableVariable public List<String> allowedOwnerIds;
        @InvocableVariable public List<String> allowedCsmIds;
        @InvocableVariable public String buyerAccountKey;
        @InvocableVariable public String filterDescription;
    }

    public class AccountCheck {
        public Boolean allowed;
        public String reason;
    }

    @InvocableMethod(label='View Resolve Access Scope' description='Resolves seller, CSM, manager, or buyer-safe data scope for the running user.' category='View')
    public static List<Scope> resolveInvocable(List<String> modes) {
        List<Scope> out = new List<Scope>();
        for (String m : modes) {
            out.add(resolve(m, null));
        }
        return out;
    }

    public static Scope resolve(String modeHint, String buyerAccountKey) {
        Scope s = new Scope();
        String m = modeHint == null ? MODE_SELLER : modeHint.toLowerCase();
        s.runningUserEmail = UserInfo.getUserEmail();
        s.data360UserId = lookupData360UserId(s.runningUserEmail);
        s.allowedOwnerIds = new List<String>();
        s.allowedCsmIds = new List<String>();
        s.buyerAccountKey = buyerAccountKey;
        if (m == MODE_BUYER || String.isNotBlank(buyerAccountKey)) {
            s.mode = MODE_BUYER;
            s.buyerSafe = true;
            s.filterDescription = 'Buyer-safe: own delivery, invoices, public list rate card only.';
            return s;
        }
        s.buyerSafe = false;
        if (m == MODE_CSM) {
            s.mode = MODE_CSM;
            if (s.data360UserId != null) {
                s.allowedCsmIds.add(s.data360UserId);
            }
            s.filterDescription = 'CSM scope: accounts where CSM is the running user.';
            return s;
        }
        if (m == MODE_MANAGER) {
            s.mode = MODE_MANAGER;
            collectTeamOwnerIds(s);
            s.filterDescription = 'Manager scope: accounts owned by direct reports.';
            return s;
        }
        s.mode = MODE_SELLER;
        if (s.data360UserId != null) {
            s.allowedOwnerIds.add(s.data360UserId);
        }
        s.filterDescription = 'Seller scope: accounts owned by the running user.';
        return s;
    }

    public static AccountCheck canAccessAccount(Scope scope, String accountId, String ownerId, String csmId) {
        AccountCheck c = new AccountCheck();
        c.allowed = true;
        if (scope == null || scope.buyerSafe) {
            c.allowed = false;
            c.reason = 'Internal account data is not visible in buyer scope.';
            return c;
        }
        if (scope.mode == MODE_SELLER && !scope.allowedOwnerIds.isEmpty() && ownerId != null && !scope.allowedOwnerIds.contains(ownerId)) {
            c.allowed = false;
            c.reason = 'Account not owned by you.';
            return c;
        }
        if (scope.mode == MODE_CSM && !scope.allowedCsmIds.isEmpty() && csmId != null && !scope.allowedCsmIds.contains(csmId)) {
            c.allowed = false;
            c.reason = 'You are not the CSM on this account.';
            return c;
        }
        if (scope.mode == MODE_MANAGER && !scope.allowedOwnerIds.isEmpty() && ownerId != null && !scope.allowedOwnerIds.contains(ownerId)) {
            c.allowed = false;
            c.reason = 'Account not on your team.';
            return c;
        }
        return c;
    }

    static String lookupData360UserId(String email) {
        if (String.isBlank(email)) {
            return null;
        }
        String esc = String.escapeSingleQuotes(email);
        try {
            List<SObject> rows = Database.query(
                'SELECT Id__c FROM User_ViewRC__dll WHERE Email__c = \'' + esc + '\' LIMIT 1'
            );
            if (!rows.isEmpty()) {
                return String.valueOf(rows[0].get('Id__c'));
            }
        } catch (Exception e) {
            return null;
        }
        return null;
    }

    static void collectTeamOwnerIds(Scope s) {
        String mgrId = s.data360UserId;
        if (mgrId == null) {
            return;
        }
        try {
            for (SObject u : Database.query(
                'SELECT Id__c FROM User_ViewRC__dll WHERE ManagerId__c = \'' + String.escapeSingleQuotes(mgrId) + '\''
            )) {
                s.allowedOwnerIds.add(String.valueOf(u.get('Id__c')));
            }
        } catch (Exception e) {
            return;
        }
    }
}