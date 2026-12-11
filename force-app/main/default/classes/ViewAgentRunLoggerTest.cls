@IsTest
private class ViewAgentRunLoggerTest {
    @IsTest
    static void storesGuardrailHitsAndLatency() {
        ViewAgentRunLogger.Request request = new ViewAgentRunLogger.Request();
        request.viewKey = 'RUN-TEST';
        request.agentName = 'view-proposal';
        request.topic = 'proposal';
        request.inputText = '40 percent off CTV';
        request.toolCalls = 'View_Price_Lines';
        request.outcome = 'reject';
        request.guardrailHits = 'below_floor';
        request.latencyMs = 12;
        request.modelName = 'unspecified';
        request.backendName = 'apex';
        ViewAgentRunLogger.Result result = ViewAgentRunLogger.logRuns(
            new List<ViewAgentRunLogger.Request>{ request }
        )[0];
        Agent_Run_Log__c row = [
            SELECT Guardrail_Hits__c, Latency_Ms__c, Outcome__c, Agent__c
            FROM Agent_Run_Log__c
            WHERE Id = :result.logId
        ];
        System.assertEquals('RUN-TEST', result.viewKey);
        System.assertEquals('below_floor', row.Guardrail_Hits__c);
        System.assertEquals(12, row.Latency_Ms__c.intValue());
        System.assertEquals('reject', row.Outcome__c);
        System.assertEquals('view-proposal', row.Agent__c);
    }
}
