/**
 * Weekly learning job: reads the agent's own run logs (Agent_Run_Log__c, agent-generated, not CRM data),
 * creates one "Playbook suggestion" Task per seller and one knowledge-gap Task for the admin.
 * Schedule: System.schedule('View weekly learning', '0 0 6 ? * MON', new ViewWeeklyLearning());
 */
public with sharing class ViewWeeklyLearning implements Schedulable {
    public void execute(SchedulableContext sc) { run(); }
    public static Integer run() {
        Datetime since = Datetime.now().addDays(-7);
        Integer accepted = 0, escalated = 0, rejected = 0, practiceCount = 0;
        Decimal practiceScoreSum = 0;
        List<String> gaps = new List<String>();
        for (Practice_Session__c ps : [
            SELECT Score__c FROM Practice_Session__c WHERE CreatedDate >= :since LIMIT 500
        ]) {
            practiceCount++;
            practiceScoreSum += ps.Score__c == null ? 0 : ps.Score__c;
        }
        for (Agent_Run_Log__c l : [SELECT Topic__c, Outcome__c, Input__c, Guardrail_Hits__c FROM Agent_Run_Log__c WHERE CreatedDate >= :since LIMIT 2000]) {
            String o = l.Outcome__c == null ? '' : l.Outcome__c.toLowerCase();
            if (o.contains('accept')) accepted++;
            else if (o.contains('escalat')) escalated++;
            else if (o.contains('reject')) rejected++;
            if (o.contains('fallback') || o.contains('no answer') || o.contains('unanswered') || o.contains('escalat')) { gaps.add('[' + l.Topic__c + '] ' + (l.Input__c == null ? '' : l.Input__c.left(120))); }
        }
        Integer total = accepted + escalated + rejected;
        String suggestion;
        if (total == 0) suggestion = 'No negotiations logged this week. Keep your playbook as is.';
        else if (escalated * 2 > total) suggestion = 'Over half of your rounds escalated past 15%. Open closer to list and trade scope (longer flight, add-ons) instead of price.';
        else if (rejected * 2 > total) suggestion = 'Most buyer offers were below the floor. Lead with your preferred bundles so the buyer sees value above the floor.';
        else suggestion = 'Win pattern holds (' + accepted + ' of ' + total + ' accepted). Consider opening 1-2 points higher.';
        if (practiceCount > 0) {
            Decimal avg = (practiceScoreSum / practiceCount).setScale(0, RoundingMode.HALF_UP);
            suggestion += ' Coaching: ' + practiceCount + ' practice session(s), avg score ' + avg + '.';
        }
        List<Task> ts = new List<Task>{
            new Task(OwnerId = UserInfo.getUserId(), Subject = 'Playbook suggestion', Description = suggestion, Status = 'Not Started', ActivityDate = Date.today().addDays(7)),
            new Task(OwnerId = UserInfo.getUserId(), Subject = 'Agent knowledge gaps (' + gaps.size() + ')', Description = gaps.isEmpty() ? 'None this week.' : String.join(gaps, '\n').left(32000), Status = 'Not Started', ActivityDate = Date.today().addDays(7))
        };
        insert ts;
        return total;
    }
}
