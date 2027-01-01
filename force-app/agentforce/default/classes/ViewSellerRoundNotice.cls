/**
 * After a negotiation round, leaves a short Task for the owning seller (matched by email, else the running user).
 * Slack posting from a flow is not set up, so a Task is used.
 */
public with sharing class ViewSellerRoundNotice {
    public class Req {
        @InvocableVariable(required=true) public String accountName;
        @InvocableVariable public String ownerEmail;
        @InvocableVariable(required=true) public String roundSummary;
    }
    public class Res { @InvocableVariable public String taskId; }
    @InvocableMethod(label='View Notify Seller Of Round' description='Creates a Task for the account owner summarising one negotiation round.' category='View')
    public static List<Res> notifySeller(List<Req> reqs) {
        List<Task> ts = new List<Task>();
        for (Req r : reqs) {
            Id owner = UserInfo.getUserId();
            if (String.isNotBlank(r.ownerEmail)) {
                for (User u : [SELECT Id FROM User WHERE Email = :r.ownerEmail AND IsActive = true LIMIT 1]) { owner = u.Id; }
            }
            ts.add(new Task(OwnerId = owner, Subject = ('Negotiation round: ' + r.accountName).left(255), Description = r.roundSummary, Status = 'Not Started', Priority = 'Normal', ActivityDate = Date.today()));
        }
        insert ts;
        List<Res> out = new List<Res>();
        for (Task t : ts) { Res x = new Res(); x.taskId = t.Id; out.add(x); }
        return out;
    }
}
