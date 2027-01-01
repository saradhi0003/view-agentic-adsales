// View connector: remote MCP server + OAuth 2.1 authorization server for Claude / ChatGPT / Gemini. One front door
// for every persona. Users sign in with an emailed code (Supabase Auth); identity is that email.
// - Buyers (buyer_users -> buyer_orgs -> buyer_accounts): tool ask_view_seller -> Agentforce agent View_Buyer_Desk, with the
//   buyer's type and allowed Salesforce Account Ids as session variables.
// - Internal View team (public.team_users, persona seller | sales_manager | ops | finance | executive): tool
//   ask_view_sales_assistant -> View_Sales_Assistant, with a one-line persona prefix on every message (no variables), and
//   ask_view_metrics -> read-only Data 360 metrics, scoped by persona (lib/metrics.js).
// One sign-in may hold both identities and then sees all of them.
// Stateless: client ids, auth codes and tokens are HMAC-signed JWTs. Env: PUBLIC_BASE, JWT_SECRET, SUPABASE_URL,
// SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY, SF_DOMAIN, SF_CLIENT_ID, SF_CLIENT_SECRET, SF_AGENT_ID (View_Buyer_Desk),
// SF_SALES_AGENT_ID (View_Sales_Assistant), VIEW_CONNECTOR_KEY, VIEW_TESTER_ACCOUNTS, GMAIL_SMTP_USER, GMAIL_APP_PASSWORD.
import crypto from 'node:crypto';
import { METRICS_TOOL, askViewMetrics } from '../lib/metrics.js';

const API = 'https://api.salesforce.com/einstein/ai-agent/v1';
const PROTOCOL = '2025-06-18';
const base = () => (process.env.PUBLIC_BASE || 'https://view-buyer-connector.vercel.app').replace(/\/$/, '');
const now = () => Math.floor(Date.now() / 1000);

// ---------- signed tokens ----------
const b64u = (x) => Buffer.from(x).toString('base64url');
const hmac = (s) => crypto.createHmac('sha256', process.env.JWT_SECRET).update(s).digest('base64url');
export function sign(payload, ttl) {
  const body = { ...payload, iat: now() };
  if (ttl) body.exp = now() + ttl;
  const h = b64u(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const p = b64u(JSON.stringify(body));
  return h + '.' + p + '.' + hmac(h + '.' + p);
}
export function verify(tok, type) {
  try {
    const [h, p, s] = String(tok).split('.');
    const want = hmac(h + '.' + p);
    if (!s || s.length !== want.length || !crypto.timingSafeEqual(Buffer.from(s), Buffer.from(want))) return null;
    const body = JSON.parse(Buffer.from(p, 'base64url').toString());
    if (body.exp && body.exp < now()) return null;
    if (type && body.t !== type) return null;
    return body;
  } catch {
    return null;
  }
}

// ---------- Supabase ----------
const sbUrl = () => process.env.SUPABASE_URL.replace(/\/$/, '');
const sec = () => ({ apikey: process.env.SUPABASE_SECRET_KEY, Authorization: 'Bearer ' + process.env.SUPABASE_SECRET_KEY });
export function buyerOf(user) {
  const b = user && user.app_metadata && user.app_metadata.view_buyer;
  if (!b || !b.type || !Array.isArray(b.accounts) || !b.accounts.length) return null;
  return { type: b.type, org: b.org || '', accounts: b.accounts.map((a) => ({ id: String(a.id), label: String(a.label || a.id) })) };
}
async function sbUserByToken(accessToken) {
  const r = await fetch(sbUrl() + '/auth/v1/user', { headers: { apikey: process.env.SUPABASE_PUBLISHABLE_KEY, Authorization: 'Bearer ' + accessToken } });
  return r.ok ? r.json() : null;
}
async function sbUserById(id) {
  const r = await fetch(sbUrl() + '/auth/v1/admin/users/' + encodeURIComponent(id), { headers: sec() });
  return r.ok ? r.json() : null;
}
// Buyer scope comes from buyer_users -> buyer_orgs -> buyer_accounts (read on every call, so a removed or
// deactivated row revokes access). app_metadata.view_buyer is used only when the user has no buyer_users row.
async function sbBuyerFromTables(user) {
  const q = (path) => fetch(sbUrl() + '/rest/v1/' + path, { headers: sec() });
  const email = encodeURIComponent(String(user.email || '').toLowerCase());
  const r = await q('buyer_users?select=active,buyer_org_id&email=eq.' + email);
  if (!r.ok) return { found: false }; // tables missing or unreadable: fall back
  const rows = await r.json();
  if (!rows.length) return { found: false };
  if (!rows[0].active) return { found: true, buyer: null };
  const org = rows[0].buyer_org_id;
  const [ro, ra] = await Promise.all([
    q('buyer_orgs?select=name,buyer_type&id=eq.' + org),
    q('buyer_accounts?select=sf_account_id,label&buyer_org_id=eq.' + org + '&order=label'),
  ]);
  if (!ro.ok || !ra.ok) return { found: true, buyer: null };
  const orgs = await ro.json();
  const accts = await ra.json();
  if (!orgs.length || !accts.length) return { found: true, buyer: null };
  return { found: true, buyer: { type: orgs[0].buyer_type, org: orgs[0].name, accounts: accts.map((x) => ({ id: String(x.sf_account_id), label: String(x.label) })) } };
}
async function sbBuyer(user) {
  if (!user) return null;
  try {
    const t = await sbBuyerFromTables(user);
    if (t.found) return t.buyer;
  } catch {}
  return buyerOf(user);
}
// Internal team identity from public.team_users (read on every call, so setting active=false revokes access).
async function sbTeam(user) {
  const email = String((user && user.email) || '').toLowerCase();
  if (!email) return null;
  try {
    const r = await fetch(
      sbUrl() + '/rest/v1/team_users?select=display_name,persona,business_unit&email=eq.' + encodeURIComponent(email) + '&active=eq.true',
      { headers: sec() },
    );
    if (!r.ok) return null; // table missing or unreadable: no team identity
    const rows = await r.json();
    if (!Array.isArray(rows) || !rows.length) return null;
    return { persona: String(rows[0].persona), name: String(rows[0].display_name), unit: rows[0].business_unit ? String(rows[0].business_unit) : '' };
  } catch {
    return null;
  }
}
// A sign-in is allowed when the user is an active buyer OR an active team user.
async function sbAccess(user) {
  if (!user) return null;
  const [buyer, team] = await Promise.all([sbBuyer(user), sbTeam(user)]);
  return buyer || team ? { buyer, team } : null;
}
async function sbUserByEmail(email) {
  const r = await fetch(sbUrl() + '/auth/v1/admin/users?per_page=1000', { headers: sec() });
  if (!r.ok) return null;
  const list = (await r.json()).users || [];
  return list.find((u) => (u.email || '').toLowerCase() === email.toLowerCase()) || null;
}
async function sbSendLink(email, redirectTo) {
  const r = await fetch(sbUrl() + '/auth/v1/otp?redirect_to=' + encodeURIComponent(redirectTo), {
    method: 'POST',
    headers: { apikey: process.env.SUPABASE_PUBLISHABLE_KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, create_user: false }),
  });
  return r.ok;
}

// ---------- Gmail SMTP (implicit TLS, port 465) ----------
import tls from 'node:tls';
function smtpSend({ to, subject, html }) {
  const user = process.env.GMAIL_SMTP_USER || 'raghu@invalid';
  const pass = (process.env.GMAIL_APP_PASSWORD || '').replace(/\s+/g, '');
  return new Promise((resolve, reject) => {
    if (!process.env.GMAIL_APP_PASSWORD) return reject(new Error('smtp_not_configured'));
    const sock = tls.connect({ host: 'smtp.gmail.com', port: 465, servername: 'smtp.gmail.com' });
    sock.setTimeout(15000, () => { sock.destroy(); reject(new Error('smtp_timeout')); });
    let buf = '';
    const waiters = [];
    sock.on('data', (d) => {
      buf += d.toString();
      // a reply ends with a line "NNN text"
      const lines = buf.split('\r\n');
      for (let i = 0; i < lines.length - 1; i++) {
        if (/^\d{3} /.test(lines[i])) {
          const code = parseInt(lines[i].slice(0, 3), 10);
          buf = lines.slice(i + 1).join('\r\n');
          const w = waiters.shift();
          if (w) w(code);
          break;
        }
      }
    });
    sock.on('error', (e) => reject(new Error('smtp_socket_' + (e.code || 'error'))));
    const reply = () => new Promise((r) => waiters.push(r));
    const send = (s) => sock.write(s + '\r\n');
    const expect = async (want, step) => {
      const c = await reply();
      if (c !== want) throw new Error('smtp_' + step + '_' + c);
    };
    (async () => {
      try {
        await expect(220, 'greet');
        send('EHLO view-buyer-connector'); await expect(250, 'ehlo');
        send('AUTH LOGIN'); await expect(334, 'auth');
        send(Buffer.from(user).toString('base64')); await expect(334, 'user');
        send(Buffer.from(pass).toString('base64')); await expect(235, 'pass');
        send('MAIL FROM:<' + user + '>'); await expect(250, 'from');
        send('RCPT TO:<' + to + '>'); await expect(250, 'rcpt');
        send('DATA'); await expect(354, 'data');
        const b64 = Buffer.from(html, 'utf8').toString('base64').replace(/(.{76})/g, '$1\r\n');
        const msg = [
          'From: View Seller Desk <' + user + '>',
          'To: <' + to + '>',
          'Subject: ' + subject,
          'MIME-Version: 1.0',
          'Content-Type: text/html; charset=utf-8',
          'Content-Transfer-Encoding: base64',
          'Date: ' + new Date().toUTCString(),
          '',
          b64,
          '.',
        ].join('\r\n');
        sock.write(msg + '\r\n'); await expect(250, 'queued');
        send('QUIT');
        sock.end();
        resolve(true);
      } catch (e) {
        sock.destroy();
        reject(e);
      }
    })();
  });
}
const escHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
async function sendSignInEmail(to, link) {
  const html = '<div style="font:16px system-ui,Arial;color:#111"><p>Use this link to sign in to the View seller desk. It works once and expires soon.</p><p><a href="' + escHtml(link) + '" style="display:inline-block;background:#111;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none">Sign in to View</a></p><p style="color:#666;font-size:13px">If you did not request this, you can ignore this email.</p></div>';
  await smtpSend({ to, subject: 'Your View sign-in link', html });
}
async function sbGenerateLink(email, redirectTo) {
  const r = await fetch(sbUrl() + '/auth/v1/admin/generate_link', {
    method: 'POST',
    headers: { ...sec(), 'Content-Type': 'application/json' },
    body: JSON.stringify({ type: 'magiclink', email, redirect_to: redirectTo }),
  });
  if (!r.ok) throw new Error('generate_link_' + r.status);
  const j = await r.json();
  const link = j.action_link || (j.properties && j.properties.action_link);
  if (!link) throw new Error('generate_link_no_link');
  return link;
}


async function sbGenerateOtp(email) {
  const r = await fetch(sbUrl() + '/auth/v1/admin/generate_link', {
    method: 'POST',
    headers: { ...sec(), 'Content-Type': 'application/json' },
    body: JSON.stringify({ type: 'magiclink', email }),
  });
  if (!r.ok) throw new Error('generate_link_' + r.status);
  const j = await r.json();
  const otp = j.email_otp || (j.properties && j.properties.email_otp);
  if (!otp) throw new Error('generate_link_no_otp');
  return String(otp);
}
async function sendCodeEmail(to, code) {
  const html = '<div style="font:16px system-ui,Arial;color:#111"><p>Your View sign-in code:</p><p style="font-size:32px;letter-spacing:6px;font-weight:bold">' + escHtml(code) + '</p><p>Enter it on the View sign-in page. It expires in 10 minutes. If you did not request this, ignore this email.</p></div>';
  await smtpSend({ to, subject: 'Your View sign-in code', html });
}
// Attempt counter stored in the auth user's admin-only app_metadata (shared across serverless instances).
async function bumpAttempts(email, nonce, reset) {
  const user = await sbUserByEmail(email);
  if (!user) return reset ? 0 : 1;
  const meta = user.app_metadata || {};
  const cur = meta.view_otp && meta.view_otp.n === nonce ? meta.view_otp.tries || 0 : 0;
  const tries = reset ? 0 : cur + 1;
  await fetch(sbUrl() + '/auth/v1/admin/users/' + user.id, {
    method: 'PUT',
    headers: { ...sec(), 'Content-Type': 'application/json' },
    body: JSON.stringify({ app_metadata: { ...meta, view_otp: { n: nonce, tries } } }),
  });
  return tries;
}

// ---------- Agent API ----------
let cached = { token: null, exp: 0 };
async function sfToken() {
  if (cached.token && Date.now() < cached.exp) return cached.token;
  const r = await fetch(process.env.SF_DOMAIN + '/services/oauth2/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'client_credentials', client_id: process.env.SF_CLIENT_ID, client_secret: process.env.SF_CLIENT_SECRET }),
  });
  if (!r.ok) throw new Error('Salesforce token request failed (' + r.status + ')');
  cached = { token: (await r.json()).access_token, exp: Date.now() + 20 * 60 * 1000 };
  return cached.token;
}
const clean = (s) => String(s).replace(/[;|]/g, ' ').trim();
const buyerVariables = (buyer) => [
  { name: 'BuyerType', type: 'Text', value: buyer.type },
  { name: 'AllowedAccounts', type: 'Text', value: buyer.accounts.map((a) => a.id + '|' + clean(a.label)).join(';') },
];
// variables === null: the session is created with no variables field at all (View_Sales_Assistant declares none, and
// the Agent API rejects unknown variables).
async function newSession(tok, agentId, variables) {
  const body = {
    externalSessionKey: crypto.randomUUID(),
    instanceConfig: { endpoint: process.env.SF_DOMAIN },
    streamingCapabilities: { chunkTypes: ['Text'] },
    bypassUser: true,
  };
  if (variables) body.variables = variables;
  const r = await fetch(API + '/agents/' + agentId + '/sessions', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + tok, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error('Agent session failed (' + r.status + ')');
  return (await r.json()).sessionId;
}
const send = (tok, sid, text) =>
  fetch(API + '/sessions/' + sid + '/messages', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + tok, 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: { sequenceId: Date.now(), type: 'Text', text }, variables: [] }),
  });
// A session handle only works for the sign-in AND the tool it was issued to, so a buyer-desk handle can't be replayed
// on the sales-assistant tool and vice versa.
const handleFor = (sid, subject, tool) => sid + '.' + hmac('sh|' + sid + '|' + subject + '|' + tool).slice(0, 22);
function sidFromHandle(handle, subject, tool) {
  const h = String(handle || '');
  const i = h.lastIndexOf('.');
  if (i < 1) return null;
  const sid = h.slice(0, i);
  const want = handleFor(sid, subject, tool);
  return want.length === h.length && crypto.timingSafeEqual(Buffer.from(want), Buffer.from(h)) ? sid : null;
}
async function askAgent({ tool, agentId, variables, text, handle, who }) {
  const tok = await sfToken();
  let sid = handle ? sidFromHandle(handle, who.subject, tool) : null;
  if (handle && !sid) throw new Error('That session_id is not valid for this sign-in. Leave it out to start a new conversation.');
  if (!sid) sid = await newSession(tok, agentId, variables);
  let r = await send(tok, sid, text);
  if (r.status === 404 || r.status === 410) {
    sid = await newSession(tok, agentId, variables);
    r = await send(tok, sid, text);
  }
  if (!r.ok) throw new Error('Agent message failed (' + r.status + ')');
  const j = await r.json();
  const reply = (j.messages || []).map((m) => m.message).filter(Boolean).join('\n\n');
  return { reply, session_id: handleFor(sid, who.subject, tool) };
}
export function askViewSeller(message, handle, who) {
  return askAgent({ tool: 'ask_view_seller', agentId: process.env.SF_AGENT_ID, variables: buyerVariables(who.buyer), text: message, handle, who });
}
// One line of persona context in front of every message to View_Sales_Assistant. Brackets, pipes and line breaks are
// stripped from the stored values so the line can't be broken out of.
const ctxVal = (s, dflt) => String(s || '').replace(/[\[\]|\r\n]+/g, ' ').replace(/\s+/g, ' ').trim() || dflt;
export const personaLine = (who) =>
  '[View user: ' + ctxVal(who.team.name, 'unknown') + ' ' + ctxVal(who.email, 'unknown') + ' | persona: ' + ctxVal(who.team.persona, 'unknown') +
  ' | unit: ' + ctxVal(who.team.unit, 'none') + ']';
export function askViewSalesAssistant(message, handle, who) {
  return askAgent({
    tool: 'ask_view_sales_assistant',
    agentId: process.env.SF_SALES_AGENT_ID,
    variables: null,
    text: personaLine(who) + '\n' + message,
    handle,
    who,
  });
}

// ---------- identity for /mcp ----------
const DEMO_TESTER_ACCOUNTS = [
  { id: '001VIEW000000001AAA', label: 'Bluepeak Media' },
  { id: '001VIEW000000002AAA', label: 'Bluepeak Social' },
  { id: '001VIEW000000003AAA', label: 'Brightside Insurance' },
  { id: '001VIEW000000004AAA', label: 'Capricorn Coffee' },
];
export function testerAccounts() {
  const raw = process.env.VIEW_TESTER_ACCOUNTS;
  if (!raw || !String(raw).trim()) return DEMO_TESTER_ACCOUNTS;
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed) || !parsed.length) return DEMO_TESTER_ACCOUNTS;
    const accounts = parsed
      .map((row) => ({ id: String(row && row.id ? row.id : ''), label: String((row && (row.label || row.id)) || '') }))
      .filter((row) => row.id);
    return accounts.length ? accounts : DEMO_TESTER_ACCOUNTS;
  } catch {
    return DEMO_TESTER_ACCOUNTS;
  }
}
function testerBuyer() {
  return { type: 'agency', org: 'View tester (shared key)', accounts: testerAccounts() };
}
async function identify(req, url) {
  const h = req.headers['authorization'] || '';
  const key = process.env.VIEW_CONNECTOR_KEY;
  if (key && (h === 'Bearer ' + key || url.searchParams.get('key') === key)) return { subject: 'shared-key', email: null, buyer: testerBuyer(), team: null };
  if (h.startsWith('Bearer ')) {
    const t = verify(h.slice(7), 'at');
    if (t) {
      const user = await sbUserById(t.sub);
      const a = await sbAccess(user);
      if (a) return { subject: t.sub, email: String(user.email || '').toLowerCase(), buyer: a.buyer, team: a.team };
    }
  }
  return null;
}

// ---------- MCP ----------
const SELLER_TOOL = {
  name: 'ask_view_seller',
  title: 'Ask the View seller desk',
  description:
    'Talk to the View seller desk (View ad sales, fictional demo) as a buyer: ask for rates, price proposals (CTV impressions, Homepage Takeover days), or make offers. ' +
    'Agencies should say which client a request is for. Prices and totals come from View pricing rules. Pass the returned session_id on later calls to keep the same negotiation going.',
  inputSchema: {
    type: 'object',
    properties: {
      message: { type: 'string', description: 'What the buyer says to the seller desk.' },
      session_id: { type: 'string', description: 'session_id from a previous reply, to continue the same conversation.' },
    },
    required: ['message'],
  },
};
const SALES_TOOL = {
  name: 'ask_view_sales_assistant',
  title: 'Ask View Sales Assistant',
  description:
    'For internal View business users (sellers, sales managers, ad ops, finance, executives; View ad sales, fictional demo): ask View Sales Assistant ' +
    'about accounts, flight pacing, invoices and AR, makegoods, forecasts, deal desk and pricing. It pulls in every specialist the question needs and ' +
    'returns one answer. Prices come only from View pricing rules. Pass the returned session_id on later calls to keep the same conversation going.',
  inputSchema: {
    type: 'object',
    properties: {
      message: { type: 'string', description: 'What the View team member asks.' },
      session_id: { type: 'string', description: 'session_id from a previous reply, to continue the same conversation.' },
    },
    required: ['message'],
  },
};
// Each tool: who may hold it, how to call it, and the label used in error text. A `query` tool takes structured
// arguments and returns data; the others take a message and return an agent reply.
const TOOLS = [
  { def: SELLER_TOOL, holds: (who) => !!who.buyer, call: askViewSeller, label: 'Seller desk', ready: () => true },
  { def: SALES_TOOL, holds: (who) => !!who.team, call: askViewSalesAssistant, label: 'Sales assistant', ready: () => !!process.env.SF_SALES_AGENT_ID },
  {
    def: METRICS_TOOL,
    holds: (who) => !!who.team,
    query: (args, who) => askViewMetrics(args, who, { domain: process.env.SF_DOMAIN, getToken: sfToken }),
    label: 'Metrics',
  },
];
const toolsFor = (who) => TOOLS.filter((t) => t.holds(who));
function instructionsFor(who) {
  const lines = [];
  for (const t of toolsFor(who)) {
    if (t.def === SELLER_TOOL) lines.push('Use ask_view_seller to talk to the View seller desk as a buyer. Agencies: name the client.');
    if (t.def === SALES_TOOL) lines.push('Use ask_view_sales_assistant for internal View questions (accounts, pacing, invoices, makegoods, forecasts, deal desk, pricing).');
    if (t.def === METRICS_TOOL) lines.push('Use ask_view_metrics for exact numbers: booked revenue, pacing, overdue AR, sell-through, effective CPM.');
  }
  if (!lines.length) return 'No tools are available for this sign-in.';
  return lines.join(' ') + ' Keep passing session_id.';
}
async function rpc(msg, who) {
  const { id, method, params } = msg;
  if (id === undefined || id === null) return null;
  const ok = (result) => ({ jsonrpc: '2.0', id, result });
  switch (method) {
    case 'initialize':
      return ok({
        protocolVersion: params?.protocolVersion || PROTOCOL,
        capabilities: { tools: { listChanged: false } },
        serverInfo: { name: 'view-connector', version: '0.3.0' },
        instructions: instructionsFor(who),
      });
    case 'ping':
      return ok({});
    case 'tools/list':
      return ok({ tools: toolsFor(who).map((t) => t.def) });
    case 'tools/call': {
      const t = TOOLS.find((x) => x.def.name === params?.name);
      if (!t) return { jsonrpc: '2.0', id, error: { code: -32602, message: 'Unknown tool' } };
      if (!t.holds(who)) return { jsonrpc: '2.0', id, error: { code: -32602, message: 'Not allowed for this sign-in' } };
      const a = params.arguments || {};
      if (t.query) {
        try {
          const out = await t.query(a, who);
          return ok({ content: [{ type: 'text', text: JSON.stringify(out) }], structuredContent: out });
        } catch (e) {
          return ok({ content: [{ type: 'text', text: t.label + ' error: ' + e.message }], isError: true });
        }
      }
      if (!a.message) return ok({ content: [{ type: 'text', text: 'message is required' }], isError: true });
      if (!t.ready()) return ok({ content: [{ type: 'text', text: t.label + ' not configured' }], isError: true });
      try {
        const out = await t.call(String(a.message), a.session_id ? String(a.session_id) : undefined, who);
        return ok({ content: [{ type: 'text', text: out.reply + '\n\n(session_id: ' + out.session_id + ')' }], structuredContent: out });
      } catch (e) {
        return ok({ content: [{ type: 'text', text: t.label + ' unavailable: ' + e.message }], isError: true });
      }
    }
    default:
      return { jsonrpc: '2.0', id, error: { code: -32601, message: 'Method not found' } };
  }
}

// ---------- OAuth ----------
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const page = (title, body) =>
  '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>' + esc(title) +
  '</title><style>body{font:16px system-ui;max-width:420px;margin:12vh auto;padding:0 20px;color:#111}input,button{font:inherit;padding:10px;width:100%;box-sizing:border-box;margin-top:10px}button{background:#111;color:#fff;border:0;border-radius:6px;cursor:pointer}small{color:#666}</style>' +
  body;
function redirectOk(uri) {
  try {
    const u = new URL(uri);
    return u.protocol === 'https:' || (u.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(u.hostname));
  } catch {
    return false;
  }
}
function metaAS() {
  const b = base();
  return {
    issuer: b,
    authorization_endpoint: b + '/authorize',
    token_endpoint: b + '/token',
    registration_endpoint: b + '/register',
    response_types_supported: ['code'],
    grant_types_supported: ['authorization_code', 'refresh_token'],
    code_challenge_methods_supported: ['S256'],
    token_endpoint_auth_methods_supported: ['none'],
    scopes_supported: ['mcp'],
  };
}
async function parseBody(req) {
  const ct = String(req.headers['content-type'] || '');
  let raw = req.body;
  if (raw === undefined) {
    const chunks = [];
    for await (const c of req) chunks.push(c);
    raw = Buffer.concat(chunks).toString('utf8');
  }
  if (raw && typeof raw === 'object' && !Buffer.isBuffer(raw)) return raw;
  raw = Buffer.isBuffer(raw) ? raw.toString('utf8') : String(raw || '');
  if (!raw) return {};
  if (ct.includes('json')) return JSON.parse(raw);
  return Object.fromEntries(new URLSearchParams(raw));
}

export default async function handler(req, res) {
  const url = new URL(req.url, base());
  const path = url.pathname.replace(/\/+$/, '') || '/';
  const json = (status, obj, extra = {}) => {
    res.statusCode = status;
    res.setHeader('Content-Type', 'application/json');
    res.setHeader('Cache-Control', 'no-store');
    for (const [k, v] of Object.entries(extra)) res.setHeader(k, v);
    res.end(JSON.stringify(obj));
  };
  const html = (status, s) => {
    res.statusCode = status;
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    res.end(s);
  };
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'authorization, content-type, mcp-protocol-version, mcp-session-id');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  if (req.method === 'OPTIONS') {
    res.statusCode = 204;
    return res.end();
  }
  try {
    // discovery
    if (path.startsWith('/.well-known/oauth-protected-resource'))
      return json(200, { resource: base() + '/mcp', authorization_servers: [base()], bearer_methods_supported: ['header'], scopes_supported: ['mcp'] });
    if (path.startsWith('/.well-known/oauth-authorization-server') || path.startsWith('/.well-known/openid-configuration'))
      return json(200, metaAS());

    // dynamic client registration
    if (path === '/register' && req.method === 'POST') {
      const b = await parseBody(req);
      const uris = Array.isArray(b.redirect_uris) ? b.redirect_uris.map(String) : [];
      if (!uris.length || !uris.every(redirectOk)) return json(400, { error: 'invalid_redirect_uri' });
      const name = String(b.client_name || 'MCP client').slice(0, 80);
      return json(201, {
        client_id: sign({ t: 'client', ru: uris, n: name }),
        client_name: name,
        redirect_uris: uris,
        grant_types: ['authorization_code', 'refresh_token'],
        response_types: ['code'],
        token_endpoint_auth_method: 'none',
      });
    }

    // authorize: email form, then code entry in the same tab (no magic link)
    if (path === '/authorize') {
      const form = req.method === 'POST' ? await parseBody(req) : Object.fromEntries(url.searchParams);
      const codePage = (ticket, email, msg, status = 200) =>
        html(status, page('Enter your code', '<h2>Enter your sign-in code</h2>' + (msg ? '<p style="color:#b00020">' + esc(msg) + '</p>' : '') + '<p>If <b>' + esc(email) + '</b> is registered with View, we emailed it a code. Enter it below.</p><form method="post" action="/authorize"><input type="hidden" name="ticket" value="' + esc(ticket) + '"><input name="otp" inputmode="numeric" autocomplete="one-time-code" required autofocus placeholder="Code from the email"><button>Sign in</button></form><small>The code expires in 10 minutes.</small>'));

      // step 2: code submitted
      if (req.method === 'POST' && form.ticket) {
        const t = verify(form.ticket, 'otp');
        if (!t) return html(400, page('Expired', '<h2>This code has expired</h2><p>Go back to your AI app and start the connection again.</p>'));
        const tries = await bumpAttempts(t.email, t.n, false);
        if (tries > 5) return codePage(form.ticket, t.email, 'Too many attempts. Go back to your AI app and start again.', 429);
        const otp = String(form.otp || '').replace(/\s+/g, '');
        let user = null;
        if (t.reg && /^\d{6,10}$/.test(otp)) {
          const vr = await fetch(sbUrl() + '/auth/v1/verify', {
            method: 'POST',
            headers: { apikey: process.env.SUPABASE_PUBLISHABLE_KEY, 'Content-Type': 'application/json' },
            body: JSON.stringify({ type: 'email', email: t.email, token: otp }),
          });
          if (vr.ok) user = (await vr.json()).user;
        }
        if (!user || !(await sbAccess(user))) {
          const left = Math.max(0, 5 - tries);
          return codePage(form.ticket, t.email, left ? 'That code is wrong or has expired. ' + left + ' attempt' + (left === 1 ? '' : 's') + ' left.' : 'Too many attempts. Go back to your AI app and start again.', 401);
        }
        const code = sign({ t: 'code', sub: user.id, cid: t.cid, ru: t.ru, cc: t.cc }, 300);
        const sep = t.ru.includes('?') ? '&' : '?';
        res.statusCode = 302;
        res.setHeader('Location', t.ru + sep + 'code=' + encodeURIComponent(code) + (t.st ? '&state=' + encodeURIComponent(t.st) : ''));
        res.setHeader('Cache-Control', 'no-store');
        return res.end();
      }

      // step 1: email submitted
      if (req.method === 'POST' && form.ctx) {
        const c = verify(form.ctx, 'ctx');
        if (!c) return html(400, page('Expired', '<h2>This sign-in expired</h2><p>Go back to your AI app and start the connection again.</p>'));
        const email = String(form.email || '').trim().toLowerCase();
        const user = email ? await sbUserByEmail(email) : null;
        const reg = !!(user && (await sbAccess(user)));
        const n = crypto.randomUUID();
        if (reg) {
          try {
            const g = await sbGenerateOtp(email);
            if (!/@viewdemo\.test$/i.test(email)) await sendCodeEmail(email, g); // seeded demo accounts never receive email
            await bumpAttempts(email, n, true);
          } catch (e) {
            console.error('sign-in code email failed:', String(e && e.message).slice(0, 80));
            return html(502, page('Email not sent', '<h2>We could not send your sign-in code</h2><p>Please try again in a minute. If it keeps failing, contact View.</p>'));
          }
        }
        const ticket = sign({ t: 'otp', cid: c.cid, ru: c.ru, st: c.st, cc: c.cc, email, reg, n }, 600);
        return codePage(ticket, email, '');
      }

      const cl = verify(form.client_id, 'client');
      if (!cl || !cl.ru.includes(form.redirect_uri)) return html(400, page('Error', '<h2>Unknown app</h2><p>The connection request is not valid.</p>'));
      if (form.response_type !== 'code' || form.code_challenge_method !== 'S256' || !form.code_challenge)
        return html(400, page('Error', '<h2>Unsupported request</h2><p>PKCE (S256) is required.</p>'));
      const ctx = sign({ t: 'ctx', cid: form.client_id, ru: form.redirect_uri, st: form.state || '', cc: form.code_challenge }, 900);
      return html(200, page('Sign in to View', '<h2>Sign in to View</h2><p>Connect <b>' + esc(cl.n) + '</b> to the View seller desk. Enter the email registered with View.</p><form method="post" action="/authorize"><input type="hidden" name="ctx" value="' + esc(ctx) + '"><input name="email" type="email" required autofocus placeholder="you@company.com"><button>Email me a sign-in code</button></form><small>No Salesforce login needed.</small>'));
    }
    // Old magic-link landing pages are no longer used.
    if (path === '/auth/callback' || path === '/auth/complete') return html(410, page('Sign-in changed', '<h2>Sign-in now uses a code</h2><p>Go back to your AI app, connect again, and enter the code from the email.</p>'));

    // token
    if (path === '/token' && req.method === 'POST') {
      const b = await parseBody(req);
      const issue = (sub, cid) =>
        json(200, {
          access_token: sign({ t: 'at', sub }, 3600),
          token_type: 'Bearer',
          expires_in: 3600,
          refresh_token: sign({ t: 'rt', sub, cid }, 30 * 86400),
          scope: 'mcp',
        });
      if (b.grant_type === 'authorization_code') {
        const c = verify(b.code, 'code');
        const ver = String(b.code_verifier || '');
        if (!c || c.cid !== b.client_id || c.ru !== b.redirect_uri || crypto.createHash('sha256').update(ver).digest('base64url') !== c.cc)
          return json(400, { error: 'invalid_grant' });
        return issue(c.sub, c.cid);
      }
      if (b.grant_type === 'refresh_token') {
        const t = verify(b.refresh_token, 'rt');
        if (!t || !(await sbAccess(await sbUserById(t.sub)))) return json(400, { error: 'invalid_grant' });
        return issue(t.sub, t.cid);
      }
      return json(400, { error: 'unsupported_grant_type' });
    }

    // MCP endpoint
    if (path === '/mcp' || path === '/api/mcp' || path === '/api' || path === '/') {
      if (req.method !== 'POST') {
        res.statusCode = 405;
        res.setHeader('Allow', 'POST');
        return res.end();
      }
      const who = await identify(req, url);
      if (!who)
        return json(401, { error: 'unauthorized' }, { 'WWW-Authenticate': 'Bearer resource_metadata="' + base() + '/.well-known/oauth-protected-resource"' });
      let body;
      try {
        body = await parseBody(req);
      } catch {
        return json(400, { error: 'bad_json' });
      }
      const batch = Array.isArray(body) ? body : [body];
      const out = (await Promise.all(batch.map((m) => rpc(m, who)))).filter(Boolean);
      if (!out.length) {
        res.statusCode = 202;
        return res.end();
      }
      return json(200, Array.isArray(body) ? out : out[0]);
    }
    return json(404, { error: 'not_found' });
  } catch (e) {
    return json(500, { error: 'server_error' });
  }
}
