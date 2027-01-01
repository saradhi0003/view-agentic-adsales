/**
 * Pluggable conversation intelligence (Gong-class) via Data 360 search index. Optional; returns empty when not configured.
 * See data360/conversation-intel.yaml — do not fabricate transcripts.
 */
public with sharing class ViewConversationIntel {
    public class Req {
        @InvocableVariable(required=true label='Search text')
        public String searchText;
        @InvocableVariable(label='Account key to filter')
        public String accountKey;
    }
    public class Res {
        @InvocableVariable public Boolean configured;
        @InvocableVariable public String passages;
        @InvocableVariable public String retrieverId;
    }

    public static final String RETRIEVER_PLACEHOLDER = 'View_Conversation_Intel_Retriever';

    @InvocableMethod(label='View Search Conversation Intel' description='Optional call-transcript search over Data 360 index (wire when Gong or similar is connected).' category='View')
    public static List<Res> search(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            x.configured = false;
            x.retrieverId = RETRIEVER_PLACEHOLDER;
            x.passages =
                'Conversation intelligence is not connected. When enabled, ingest call transcripts into the Data 360 search index documented in data360/conversation-intel.yaml and bind retriever ' +
                RETRIEVER_PLACEHOLDER +
                ' in Agent Builder.';
            out.add(x);
        }
        return out;
    }
}