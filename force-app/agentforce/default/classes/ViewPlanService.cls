/**
 * Plan step: 2–3 strategy options with corroborating evidence (no writes).
 */
public with sharing class ViewPlanService {
    public class Req {
        @InvocableVariable(required=true label='Situation summary')
        public String situation;
        @InvocableVariable(label='Predict playback summary')
        public String playbackSummary;
        @InvocableVariable(label='Pricing decision from ViewPricingService')
        public String pricingDecision;
    }
    public class Res {
        @InvocableVariable public String optionOne;
        @InvocableVariable public String optionTwo;
        @InvocableVariable public String optionThree;
        @InvocableVariable public String recommended;
        @InvocableVariable public Decimal confidence;
    }

    @InvocableMethod(label='View Plan Strategies' description='Returns three strategy options with evidence for seller or CSM decisions.' category='View')
    public static List<Res> plan(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    static Res one(Req r) {
        Res res = new Res();
        res.confidence = 0.7;
        String pb = r.playbackSummary == null ? '' : r.playbackSummary;
        String pd = r.pricingDecision == null ? '' : r.pricingDecision.toLowerCase();
        res.optionOne =
            'Hold list value: counter with scope (flight length, audience data add-on) and cite playback — ' +
            pb.left(200);
        res.optionTwo =
            'Trade discount for terms: offer modest concession only under 15% off list with Net 30 unchanged; requires no Sales Director if under threshold.';
        res.optionThree =
            'Escalate early: if discount is 15%+ or on the floor, route to Sales Director with pacing and AR context from Data 360.';
        if (pd.contains('reject')) {
            res.recommended = 'Option 1 (hold); buyer offer is below floor — refuse and offer floor $33.60 or higher.';
        } else if (pd.contains('escalat')) {
            res.recommended = 'Option 3; discount at or above 15% needs Sales Director approval per company rules.';
        } else if (pd.contains('accept')) {
            res.recommended = 'Option 2; accept within guardrails and log the round.';
        } else {
            res.recommended = 'Option 2 unless playback shows repeated escalations; then Option 3.';
        }
        return res;
    }
}