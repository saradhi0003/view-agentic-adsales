// View Buyer connector: a minimal remote MCP server (Streamable HTTP, stateless JSON) for Claude.
// One tool, ask_view_seller, relays buyer messages to the customer-facing Agentforce agent
// View_Buyer_Desk through the Salesforce Agent API (client credentials). No floors or internal data
// pass through here; the agent and its Apex action are buyer-safe.
// Env: SF_DOMAIN, SF_CLIENT_ID, SF_CLIENT_SECRET, SF_AGENT_ID, VIEW_CONNECTOR_KEY.

const API = 'https://api.salesforce.com/einstein/ai-agent/v1';
const PROTOCOL = '2025-06-18';
let cached = { token: null, exp: 0 };

async function token() {
  if (cached.token && Date.now() < cached.exp) return cached.token;
  const body = new URLSearchParams({
    grant_type: 'client_credentials',
    client_id: process.env.SF_CLIENT_ID,
    client_secret: process.env.SF_CLIENT_SECRET,
  });
  const r = await fetch(process.env.SF_DOMAIN + '/services/oauth2/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body,
  });
  if (!r.ok) throw new Error('Salesforce token request failed (' + r.status + ')');
  const j = await r.json();
  cached = { token: j.access_token, exp: Date.now() + 20 * 60 * 1000 };
  return cached.token;
}

async function newSession(tok) {
  const r = await fetch(API + '/agents/' + process.env.SF_AGENT_ID + '/sessions', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + tok, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      externalSessionKey: crypto.randomUUID(),
      instanceConfig: { endpoint: process.env.SF_DOMAIN },
      streamingCapabilities: { chunkTypes: ['Text'] },
      bypassUser: true,
    }),
  });
  if (!r.ok) throw new Error('Agent session failed (' + r.status + ')');
  return (await r.json()).sessionId;
}

async function send(tok, sessionId, text) {
  return fetch(API + '/sessions/' + sessionId + '/messages', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + tok, 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: { sequenceId: Date.now(), type: 'Text', text }, variables: [] }),
  });
}

export async function askViewSeller(message, sessionId) {
  const tok = await token();
  let sid = sessionId || (await newSession(tok));
  let r = await send(tok, sid, message);
  if (r.status === 404 || r.status === 410) {
    // Session expired: start a new one and resend once.
    sid = await newSession(tok);
    r = await send(tok, sid, message);
  }
  if (!r.ok) throw new Error('Agent message failed (' + r.status + ')');
  const j = await r.json();
  const reply = (j.messages || []).map((m) => m.message).filter(Boolean).join('\n\n');
  return { reply, session_id: sid };
}

const TOOL = {
  name: 'ask_view_seller',
  title: 'Ask the View seller desk',
  description:
    'Talk to the View seller desk (View ad sales, fictional demo) as a buyer: ask for rates, price proposals (CTV impressions, Homepage Takeover days), or make offers. ' +
    'Prices and totals come from View pricing rules. Pass the returned session_id on later calls to keep the same negotiation going.',
  inputSchema: {
    type: 'object',
    properties: {
      message: { type: 'string', description: 'What the buyer says to the seller desk.' },
      session_id: { type: 'string', description: 'session_id from a previous reply, to continue the same conversation.' },
    },
    required: ['message'],
  },
};

function authorized(req) {
  const key = process.env.VIEW_CONNECTOR_KEY;
  if (!key) return false;
  const h = req.headers['authorization'] || '';
  if (h === 'Bearer ' + key) return true;
  const url = new URL(req.url, 'http://x');
  return url.searchParams.get('key') === key;
}

async function readBody(req) {
  if (req.body !== undefined) return typeof req.body === 'string' ? JSON.parse(req.body || 'null') : req.body;
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const s = Buffer.concat(chunks).toString('utf8');
  return s ? JSON.parse(s) : null;
}

async function handle(msg) {
  const { id, method, params } = msg;
  if (id === undefined || id === null) return null; // notification
  const ok = (result) => ({ jsonrpc: '2.0', id, result });
  switch (method) {
    case 'initialize':
      return ok({
        protocolVersion: params?.protocolVersion || PROTOCOL,
        capabilities: { tools: { listChanged: false } },
        serverInfo: { name: 'view-buyer', version: '0.1.0' },
        instructions: 'Use ask_view_seller to negotiate with the View seller desk. Keep passing session_id.',
      });
    case 'ping':
      return ok({});
    case 'tools/list':
      return ok({ tools: [TOOL] });
    case 'tools/call': {
      if (params?.name !== TOOL.name) return { jsonrpc: '2.0', id, error: { code: -32602, message: 'Unknown tool' } };
      const a = params.arguments || {};
      if (!a.message) return ok({ content: [{ type: 'text', text: 'message is required' }], isError: true });
      try {
        const out = await askViewSeller(String(a.message), a.session_id ? String(a.session_id) : undefined);
        return ok({
          content: [{ type: 'text', text: out.reply + '\n\n(session_id: ' + out.session_id + ')' }],
          structuredContent: out,
        });
      } catch (e) {
        return ok({ content: [{ type: 'text', text: 'Seller desk unavailable: ' + e.message }], isError: true });
      }
    }
    default:
      return { jsonrpc: '2.0', id, error: { code: -32601, message: 'Method not found' } };
  }
}

export default async function handler(req, res) {
  if (req.method === 'GET') {
    res.statusCode = 405;
    res.setHeader('Allow', 'POST');
    return res.end();
  }
  if (req.method !== 'POST') {
    res.statusCode = 405;
    return res.end();
  }
  if (!authorized(req)) {
    res.statusCode = 401;
    res.setHeader('Content-Type', 'application/json');
    return res.end(JSON.stringify({ error: 'unauthorized' }));
  }
  let body;
  try {
    body = await readBody(req);
  } catch {
    res.statusCode = 400;
    return res.end();
  }
  const batch = Array.isArray(body) ? body : [body];
  const out = (await Promise.all(batch.map(handle))).filter(Boolean);
  if (!out.length) {
    res.statusCode = 202;
    return res.end();
  }
  res.statusCode = 200;
  res.setHeader('Content-Type', 'application/json');
  res.end(JSON.stringify(Array.isArray(body) ? out : out[0]));
}
