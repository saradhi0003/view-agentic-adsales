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
            ViewCoachService.ScoreReq sreq = new ViewCoachService.ScoreReq();
            sreq.sessionKey = r.sessionKey;
            sreq.sellerReply = r.sellerReply;
            sreq.sellerContext = r.sellerContext;
            out.add(ViewCoachService.scoreOne(sreq));
        }
        return out;
    }
}