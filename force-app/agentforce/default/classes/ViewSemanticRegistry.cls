/**
 * Versioned metric catalog mirrored from data360/view-semantic-model.yaml v1.0.0.
 * Only registered metrics may be queried; no arbitrary SOQL from user text.
 */
public with sharing class ViewSemanticRegistry {
    public class MetricDef {
        public String apiName;
        public Set<String> keywords;
        public Boolean buyerSafe;
    }

    public static List<MetricDef> metrics() {
        List<MetricDef> m = new List<MetricDef>();
        m.add(kw('pacing_pct', new List<String>{'pacing', 'pace', 'delivering', 'delivery rate'}, false));
        m.add(kw('delivered_spend', new List<String>{'spend', 'delivered spend', 'revenue delivered'}, false));
        m.add(kw('ecpm', new List<String>{'ecpm', 'effective cpm', 'cpm delivered'}, true));
        m.add(kw('discount_pct_off_list', new List<String>{'discount', 'percent off', 'off list'}, false));
        m.add(kw('win_rate', new List<String>{'win rate', 'close rate', 'accept rate'}, false));
        m.add(kw('rounds_to_close', new List<String>{'rounds', 'rounds to close', 'negotiation rounds'}, false));
        m.add(kw('make_good_exposure', new List<String>{'make-good', 'make good', 'under-pace', 'under pace'}, false));
        m.add(kw('ar_overdue', new List<String>{'ar', 'overdue', 'past due', 'collections'}, false));
        m.add(kw('avails', new List<String>{'avails', 'availability', 'inventory available'}, true));
        m.add(kw('rate_card', new List<String>{'rate card', 'list price', 'floor price', 'floor', 'list'}, true));
        m.add(kw('invoice_terms', new List<String>{'payment terms', 'net 30', 'invoice terms'}, true));
        return m;
    }

    static MetricDef kw(String api, List<String> keys, Boolean buyerSafe) {
        MetricDef d = new MetricDef();
        d.apiName = api;
        d.keywords = new Set<String>();
        for (String k : keys) {
            d.keywords.add(k.toLowerCase());
        }
        d.buyerSafe = buyerSafe;
        return d;
    }

    public static List<String> matchMetrics(String question, Boolean buyerSafe) {
        String q = question == null ? '' : question.toLowerCase();
        List<String> hits = new List<String>();
        for (MetricDef d : metrics()) {
            if (buyerSafe && !d.buyerSafe && d.apiName != 'rate_card') {
                continue;
            }
            for (String k : d.keywords) {
                if (q.contains(k)) {
                    hits.add(d.apiName);
                    break;
                }
            }
        }
        if (hits.isEmpty()) {
            hits.add(buyerSafe ? 'ecpm' : 'pacing_pct');
        }
        return hits;
    }
}