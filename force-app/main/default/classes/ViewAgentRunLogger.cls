/** Inserts an Agent Run Log row. The proposal flow does the same create for admins who prefer Flow. */
public with sharing class ViewAgentRunLogger {
    public class Request {
        @InvocableVariable(required=true label='View key')
        public String viewKey;
        @InvocableVariable(required=true label='Agent name')
        public String agentName;
        @InvocableVariable(label='Topic')
        public String topic;
        @InvocableVariable(label='Input')
        public String inputText;
        @InvocableVariable(label='Tool calls')
        public String toolCalls;
        @InvocableVariable(label='Outcome')
        public String outcome;
        @InvocableVariable(label='Guardrail hits')
        public String guardrailHits;
        @InvocableVariable(label='Latency milliseconds')
        public Decimal latencyMs;
        @InvocableVariable(label='Model')
        public String modelName;
        @InvocableVariable(label='Backend')
        public String backendName;
    }

    public class Result {
        @InvocableVariable
        public Id logId;
        @InvocableVariable
        public String viewKey;
    }

    @InvocableMethod(label='View Log Agent Run' description='Inserts an Agent Run Log row.' category='View')
    public static List<Result> logRuns(List<Request> requests) {
        List<Agent_Run_Log__c> rows = new List<Agent_Run_Log__c>();
        for (Request request : requests) {
            rows.add(
                new Agent_Run_Log__c(
                    View_Key__c = request.viewKey,
                    Agent__c = request.agentName,
                    Topic__c = request.topic,
                    Input__c = request.inputText,
                    Tool_Calls__c = request.toolCalls,
                    Outcome__c = request.outcome,
                    Guardrail_Hits__c = request.guardrailHits,
                    Latency_Ms__c = request.latencyMs,
                    Model__c = request.modelName,
                    Backend__c = request.backendName,
                    Run_Timestamp__c = System.now()
                )
            );
        }
        insert rows;
        List<Result> results = new List<Result>();
        for (Agent_Run_Log__c row : rows) {
            Result result = new Result();
            result.logId = row.Id;
            result.viewKey = row.View_Key__c;
            results.add(result);
        }
        return results;
    }
}
