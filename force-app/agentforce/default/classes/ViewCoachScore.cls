public with sharing class ViewCoachScore {
    public class Req {
        @InvocableVariable(required=true) public String sessionKey;
        @InvocableVariable(required=true) public String sellerReply;
        @InvocableVariable(label='Seller context summary') public String sellerContext;
    }
    public class Res {
        @InvocableVariable public Integer score;
        @InvocableVariable public String tips;
        @InvocableVariable public String playbookGaps;
        @InvocableVariable public String practiceRecordId;
    }
    @InvocableMethod(label='View Score Coaching Reply' description='Scores seller reply and stores Practice Session.' category='View')
    public static List<Res> scoreReply(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            ViewCoachService.ScoreReq inner = new ViewCoachService.ScoreReq();
            inner.sessionKey = r.sessionKey;
            inner.sellerReply = r.sellerReply;
            inner.sellerContext = r.sellerContext;
            out.add(ViewCoachService.scoreOne(inner));
        }
        return out;
    }
}