/**
 * Slack transport for buyer escalations. One place, one callout: chat.postMessage.
 *
 * No token lives in this class, in the repo, or in any record. The request goes through Named
 * Credential View_Slack, whose External Credential View_Slack_Auth supplies the Authorization header;
 * both are deployed as placeholders and Raghu connects the Slack app and its principal in Setup.
 * Until that is done every post fails softly: posted = false with a short error code, so the
 * escalation is still logged and the buyer still gets an answer.
 */
public with sharing class ViewSlackClient {
    public static final String NAMED_CREDENTIAL = 'View_Slack';
    public static final String POST_MESSAGE_PATH = '/api/chat.postMessage';
    /** Demo fallback when View_Slack_Config__mdt.Default has no workspace id. Not a secret. */
    public static final String DEMO_WORKSPACE_ID = 'T000VIEWDEMO';
    @TestVisible
    static String workspaceOverride;
    /** Fallback channel when the account has no seller or CSM we can resolve. */
    public static final String DEFAULT_CHANNEL = '#view-buyer-desk';
    public static final String INTERNAL_MARKER = 'internal:';
    public static final String REPLY_INSTRUCTION =
        'Reply in this thread and the buyer sees it. Put anything you want kept back on its own line starting with "' +
        INTERNAL_MARKER +
        '".';

    public class PostResult {
        public Boolean posted;
        public String channel;
        public String threadTs;
        public String error;
    }

    public static String channelOrDefault(String channel) {
        return String.isBlank(channel) ? DEFAULT_CHANNEL : channel.trim();
    }

    /** Slack workspace id from Custom Metadata, or the demo placeholder. */
    public static String workspaceId() {
        if (String.isNotBlank(workspaceOverride)) {
            return workspaceOverride;
        }
        View_Slack_Config__mdt row = View_Slack_Config__mdt.getInstance('Default');
        if (row != null && String.isNotBlank(row.Workspace_Id__c)) {
            return row.Workspace_Id__c.trim();
        }
        return DEMO_WORKSPACE_ID;
    }

    /** Posts one message. Never throws: a transport problem comes back as posted = false. */
    public static PostResult post(String channel, String text) {
        PostResult out = new PostResult();
        out.posted = false;
        out.channel = channelOrDefault(channel);
        if (String.isBlank(text)) {
            out.error = 'empty_message';
            return out;
        }
        HttpRequest request = new HttpRequest();
        request.setEndpoint('callout:' + NAMED_CREDENTIAL + POST_MESSAGE_PATH);
        request.setMethod('POST');
        request.setHeader('Content-Type', 'application/json; charset=utf-8');
        request.setTimeout(20000);
        request.setBody(JSON.serialize(new Map<String, Object>{ 'channel' => out.channel, 'text' => text }));
        try {
            HttpResponse response = new Http().send(request);
            if (response.getStatusCode() != 200) {
                out.error = 'http_' + response.getStatusCode();
                return out;
            }
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
            if (Boolean.valueOf(String.valueOf(body.get('ok')))) {
                out.posted = true;
                out.threadTs = body.get('ts') == null ? null : String.valueOf(body.get('ts'));
                if (body.get('channel') != null) {
                    out.channel = String.valueOf(body.get('channel'));
                }
                return out;
            }
            out.error = body.get('error') == null ? 'slack_not_ok' : scrub(String.valueOf(body.get('error')));
        } catch (Exception e) {
            out.error = scrub(e.getTypeName() + ': ' + e.getMessage());
        }
        return out;
    }

    /**
     * Short, safe error text for Slack_Error__c. Named Credentials keep the token out of Apex, and this
     * drops anything token-shaped anyway before it can reach a record or a log.
     */
    @TestVisible
    static String scrub(String raw) {
        if (String.isBlank(raw)) {
            return null;
        }
        String safe = raw;
        for (String marker : new List<String>{ 'xoxb-', 'xoxp-', 'xoxa-', 'xapp-', 'Bearer ' }) {
            if (safe.containsIgnoreCase(marker)) {
                safe = 'redacted_credential_in_error';
                break;
            }
        }
        return safe.length() > 240 ? safe.substring(0, 240) : safe;
    }
}
