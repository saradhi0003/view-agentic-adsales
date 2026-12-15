/**
 * Seller coaching / negotiation practice. Behavior drawn from historical Agent_Run_Log__c inputs.
 */
public with sharing class ViewCoachService {
    public class ScoreReq {
        public String sessionKey;
        public String sellerReply;
        public String sellerContext;
    }
    public class ScoreRes {
        @InvocableVariable public Integer score;
        @InvocableVariable public String tips;
        @InvocableVariable public String playbookGaps;
        @InvocableVariable public String practiceRecordId;
    }

    public static ViewCoachStart.Res startOne(ViewCoachStart.Req r) {
        ViewCoachStart.Res res = new ViewCoachStart.Res();
        res.sessionKey = 'COACH-' + String.valueOf(Math.abs(Crypto.getRandomInteger()));
        String lvl = r.level == null ? 'intermediate' : r.level.toLowerCase();
        res.buyerPersona = personaFor(lvl);
        res.buyerOpening = openingFromHistory(lvl);
        res.coachingGoals =
            'Use FSD: perceive, predict, plan, act via price_lines only. CTV floor $33.60; 15%+ needs Sales Director.';
        return res;
    }

    static String personaFor(String lvl) {
        if (lvl == 'beginner') {
            return 'Budget-conscious buyer; opens aggressive then accepts reasonable counters.';
        }
        if (lvl == 'expert') {
            return 'Sophisticated procurement; anchors low and trades scope for price.';
        }
        return 'Typical agency buyer; pushes for ~15–18% off list.';
    }

    static String openingFromHistory(String lvl) {
        if (lvl == 'expert') {
            return 'Buyer offers $20.00 CPM for 2,000,000 CTV impressions (historical replay pattern).';
        }
        if (lvl == 'beginner') {
            return 'Buyer asks for $36.12 CPM for 2,000,000 CTV impressions.';
        }
        return 'Buyer offers $33.60 CPM for 2,000,000 CTV impressions (20% off list).';
    }

    public static ViewCoachScore.Res scoreOne(ScoreReq r) {
        ViewCoachScore.Res res = new ViewCoachScore.Res();
        Integer score = 70;
        List<String> tips = new List<String>();
        String reply = r.sellerReply == null ? '' : r.sellerReply.toLowerCase();
        if (reply.contains('33.60') && reply.contains('approv')) {
            score += 10;
        } else if (reply.contains('33.60')) {
            score += 5;
            tips.add('Mention Sales Director approval at 20% off list.');
        }
        if (reply.contains('below') || reply.contains('floor')) {
            score += 5;
        }
        if (reply.contains('approve') && reply.contains('18')) {
            score += 10;
        }
        if (reply.contains('accept') && reply.contains('20.00')) {
            score -= 25;
            tips.add('Never accept below the $33.60 floor.');
        }
        if (tips.isEmpty()) {
            tips.add('Lead with value and bundle trade-offs from your playbook.');
        }
        res.score = score;
        res.tips = String.join(tips, ' ');
        res.playbookGaps = String.isBlank(r.sellerContext) ? 'Load seller context for playbook-aligned tone.' : 'Check walk-away CPM vs company floor.';
        Practice_Session__c ps = new Practice_Session__c(
            Session_Key__c = r.sessionKey,
            Level__c = 'coaching',
            Score__c = score,
            Seller_Reply__c = r.sellerReply == null ? null : r.sellerReply.left(32000),
            Tips__c = res.tips.left(32000),
            User__c = UserInfo.getUserId()
        );
        insert ps;
        res.practiceRecordId = ps.Id;
        return res;
    }
}