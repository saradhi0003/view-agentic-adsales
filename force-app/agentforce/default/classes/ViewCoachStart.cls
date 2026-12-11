public with sharing class ViewCoachStart {
    public class Req {
        @InvocableVariable(required=true label='Level: beginner, intermediate, expert')
        public String level;
        @InvocableVariable(label='Product code') public String productCode;
        @InvocableVariable(label='Account key optional') public String accountKey;
    }
    public class Res {
        @InvocableVariable public String sessionKey;
        @InvocableVariable public String buyerPersona;
        @InvocableVariable public String buyerOpening;
        @InvocableVariable public String coachingGoals;
    }
    @InvocableMethod(label='View Start Coaching Session' description='Starts negotiation practice with a buyer persona from historical patterns.' category='View')
    public static List<Res> startSession(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(ViewCoachService.startOne(r));
        }
        return out;
    }
}