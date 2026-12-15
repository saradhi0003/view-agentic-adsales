// ask_view_metrics. No network: global.fetch is mocked (Supabase + Salesforce token + Data 360 Query API).
// All identities, accounts and numbers below are fictional test data.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

process.env.JWT_SECRET = 'test-only-secret';
process.env.SUPABASE_URL = 'https://sb.test';
process.env.SUPABASE_PUBLISHABLE_KEY = 'pk-test';
process.env.SUPABASE_SECRET_KEY = 'sk-test';
process.env.SF_DOMAIN = 'https://sf.test';
process.env.SF_CLIENT_ID = 'cid-test';
process.env.SF_CLIENT_SECRET = 'csec-test';
process.env.VIEW_CONNECTOR_KEY = 'shared-test-key';
process.env.PUBLIC_BASE = 'https://conn.test';

const { default: handler, sign } = await import('../api/index.js');

const PERSONAS = ['seller', 'sales_manager', 'ops', 'finance', 'executive'];
const FLIGHTS = [
  { flight: 'FL1', owner: 'OWNER_1' },
  { flight: 'FL2', owner: 'OWNER_2' },
];
const QUERY = '/services/data/v64.0/ssot/query-sql';
let calls;
let users; // Data 360 users matching the sign-in email
let onQuery; // override for the metric statement
const jres = (status, obj, headers = {}) => new Response(JSON.stringify(obj), { status, headers });
const table = (names, data, status = {}) => ({
  metadata: names.map((name) => ({ name })),
  data,
  returnedRows: data.length,
  status: { completionStatus: 'ResultsProduced', queryId: 'Q1', rowCount: data.length, ...status },
});
global.fetch = async (input, init = {}) => {
  const u = new URL(String(input));
  const body = typeof init.body === 'string' && init.body.startsWith('{') ? JSON.parse(init.body) : init.body;
  const c = { path: u.pathname, query: u.searchParams, method: init.method || 'GET', body };
  calls.push(c);
  if (u.host === 'sb.test') {
    const id = u.pathname.match(/^\/auth\/v1\/admin\/users\/(.+)$/);
    if (id) return jres(200, { id: id[1], email: id[1] + '@example.test' });
    const who = (u.searchParams.get('email') || '').replace(/^eq\./, '').split('@')[0];
    if (u.pathname === '/rest/v1/buyer_users') return jres(200, who === 'buyer' ? [{ active: true, buyer_org_id: 'org1' }] : []);
    if (u.pathname === '/rest/v1/buyer_orgs') return jres(200, [{ name: 'Org', buyer_type: 'agency' }]);
    if (u.pathname === '/rest/v1/buyer_accounts') return jres(200, [{ sf_account_id: '001A', label: 'Acct' }]);
    if (u.pathname === '/rest/v1/team_users') return jres(200, who === 'buyer' ? [] : [{ display_name: who, persona: who, business_unit: null }]);
  }
  if (u.pathname === '/services/oauth2/token') return jres(200, { access_token: 'sf-token' });
  if (u.pathname === QUERY) {
    if (/FROM "User_ViewRC__dll"/.test(body.sql)) return jres(200, table(['id'], users.map((x) => [x])));
    const p = Object.fromEntries(body.sqlParameters.map((x) => [x.name, x.value]));
    if (/^SELECT Id__c AS id FROM "Account_ViewRC__dll"/.test(body.sql)) return jres(200, table(['id'], p.account === 'My Account' ? [['001']] : []));
    if (onQuery) return onQuery(c);
    // behave like the real table: the owner clause limits rows only when the statement carries it
    const scoped = /OwnerId__c = :owner_id/.test(body.sql);
    return jres(200, table(['flight'], FLIGHTS.filter((f) => !scoped || f.owner === p.owner_id).map((f) => [f.flight])));
  }
  if (u.pathname.startsWith(QUERY + '/')) return onQuery(c);
  return jres(404, {});
};
beforeEach(() => {
  calls = [];
  users = ['OWNER_1'];
  onQuery = null;
});

async function mcp(auth, method, params) {
  const req = { method: 'POST', url: '/mcp', headers: { authorization: auth, 'content-type': 'application/json' }, body: { jsonrpc: '2.0', id: 1, method, params } };
  let out = '';
  const res = { statusCode: 200, setHeader() {}, end(s) { out = s || ''; } };
  await handler(req, res);
  return JSON.parse(out);
}
const as = (sub) => 'Bearer ' + sign({ t: 'at', sub }, 3600);
const ask = async (sub, args) => (await mcp(as(sub), 'tools/call', { name: 'ask_view_metrics', arguments: args })).result;
const queries = () => calls.filter((c) => c.path.startsWith(QUERY));
const names = async (auth) => (await mcp(auth, 'tools/list')).result.tools.map((t) => t.name);

test('every team persona lists the tool; buyers and the shared key do not', async () => {
  for (const p of PERSONAS) assert.ok((await names(as(p))).includes('ask_view_metrics'), p);
  assert.deepEqual(await names(as('buyer')), ['ask_view_seller']);
  assert.deepEqual(await names('Bearer shared-test-key'), ['ask_view_seller']);
});

test('buyer and shared-key calls get -32602 and never reach Data 360', async () => {
  for (const auth of [as('buyer'), 'Bearer shared-test-key']) {
    const r = await mcp(auth, 'tools/call', { name: 'ask_view_metrics', arguments: { metric: 'overdue_ar' } });
    assert.equal(r.error.code, -32602);
    assert.equal(r.error.message, 'Not allowed for this sign-in');
  }
  assert.equal(queries().length, 0);
});

test('seller, sales_manager and ops see only accounts they own', async () => {
  for (const p of ['seller', 'sales_manager', 'ops']) {
    for (const metric of ['pacing_pct', 'booked_revenue', 'effective_cpm']) {
      const r = (await ask(p, { metric })).structuredContent;
      assert.deepEqual(r.rows, [{ flight: 'FL1' }], p + ' ' + metric);
      assert.equal(r.scope, 'accounts owned by the signed-in user');
    }
  }
});

test('finance and executive see all accounts', async () => {
  for (const p of ['finance', 'executive']) {
    const r = (await ask(p, { metric: 'pacing_pct' })).structuredContent;
    assert.equal(r.row_count, 2);
    assert.equal(r.scope, 'all accounts');
    assert.equal(r.persona, p);
  }
  assert.ok(queries().every((c) => !/owner_id/.test(c.body.sql)));
});

test('metrics with no ownership link return nothing to a seller, with a note and no metric query', async () => {
  for (const metric of ['overdue_ar', 'sell_through']) {
    calls = [];
    const r = (await ask('seller', { metric })).structuredContent;
    assert.deepEqual(r.rows, []);
    assert.match(r.notes[0], /does not mean zero/);
    assert.equal(queries().length, 1); // user lookup only
  }
});

test('a seller with no Data 360 user, or an ambiguous one, gets no account scope', async () => {
  for (const u of [[], ['OWNER_1', 'OWNER_2']]) {
    users = u;
    const r = (await ask('seller', { metric: 'pacing_pct' })).structuredContent;
    assert.deepEqual(r.rows, []);
    assert.equal(r.scope, 'no account scope for this sign-in');
  }
});

test('a seller naming an account outside their scope is refused', async () => {
  const no = await ask('seller', { metric: 'pacing_pct', account: 'Other Account' });
  assert.equal(no.isError, true);
  assert.match(no.content[0].text, /not allowed for this sign-in/);
  assert.equal((await ask('seller', { metric: 'pacing_pct', account: 'My Account' })).isError, undefined);
});

test('invalid arguments are rejected before any Salesforce call', async () => {
  const bad = [
    [{}, /Unknown metric/],
    [{ metric: 'margin' }, /Unknown metric/],
    [{ metric: 'pacing_pct', sql: 'SELECT 1' }, /Unknown property/],
    [{ metric: 'pacing_pct', constructor: 'x' }, /Unknown property/],
    [{ metric: 'pacing_pct', account: "x' OR '1'='1" }, /account may only contain/],
    [{ metric: 'pacing_pct', flight: '' }, /flight may only contain/],
    [{ metric: 'pacing_pct', product: 'x'.repeat(81) }, /product may only contain/],
    [{ metric: 'pacing_pct', flight: ['FL1'] }, /flight may only contain/],
    [{ metric: 'pacing_pct', as_of: '2026-02-30' }, /as_of must be a valid date/],
    [{ metric: 'pacing_pct', date_from: '12/01/2026' }, /date_from must be a valid date/],
    [{ metric: 'pacing_pct', date_from: '2026-12-02', date_to: '2026-12-01' }, /after date_to/],
    [{ metric: 'pacing_pct', behind_only: 'yes' }, /behind_only/],
    [{ metric: 'pacing_pct', group_by: 'owner' }, /group_by must be one of/],
    [{ metric: 'booked_revenue', group_by: 'product' }, /can be grouped by: account/],
    [{ metric: 'overdue_ar', flight: 'FL1' }, /flight is not supported for overdue_ar/],
  ];
  for (const [args, want] of bad) {
    const r = await ask('finance', args);
    assert.equal(r.isError, true, JSON.stringify(args));
    assert.match(r.content[0].text, want);
  }
  assert.equal(calls.filter((c) => c.path.startsWith('/services/')).length, 0);
});

test('filter values travel as bind parameters, never inside the SQL', async () => {
  await ask('finance', { metric: 'effective_cpm', account: 'Zebra Co', flight: 'FL0999', product: 'QTV', date_from: '2026-01-02', date_to: '2026-03-04' });
  const { sql, sqlParameters } = queries()[0].body;
  for (const v of ['Zebra Co', 'FL0999', 'QTV', '2026-01-02', '2026-03-04']) {
    assert.ok(!sql.includes(v), v);
    assert.ok(sqlParameters.some((p) => p.value === v), v);
  }
  const bound = new Set([...sql.matchAll(/:([a-z_]+)\b/g)].map((m) => m[1]));
  assert.deepEqual([...bound].sort(), sqlParameters.map((p) => p.name).sort());
});

test('overdue AR uses the 1-30, 31-60, 61-90 and 90+ buckets', async () => {
  await ask('finance', { metric: 'overdue_ar' });
  assert.match(queries()[0].body.sql, /days <= 30 THEN '1-30' WHEN days <= 60 THEN '31-60' WHEN days <= 90 THEN '61-90' ELSE '90\+'/);
});

test('SQL fallback: an invoice is overdue only if unpaid AND due before today, for both groupings', async () => {
  for (const group_by of [undefined, 'account', 'aging_bucket']) {
    calls = [];
    await ask('finance', { metric: 'overdue_ar', ...(group_by ? { group_by } : {}) });
    const { sql, sqlParameters } = queries()[0].body;
    assert.match(sql, /CAST\(i\.due_date__c AS DATE\) < CAST\(:today AS DATE\)/);
    assert.match(sql, /COALESCE\(i\.status__c, ''\) <> 'Paid'/);
    assert.doesNotMatch(sql, /status__c\s*=\s*'Overdue'/); // the status label alone never makes an invoice overdue
    assert.equal(sqlParameters.find((p) => p.name === 'today').value, new Date().toISOString().slice(0, 10));
  }
});

test('account names with & are accepted and sent only as a bind parameter', async () => {
  const r = await ask('finance', { metric: 'booked_revenue', account: 'Harbor & Pine Agency' });
  assert.equal(r.isError, undefined);
  const { sql, sqlParameters } = queries()[0].body;
  assert.ok(!sql.includes('Harbor'));
  assert.equal(sqlParameters.find((p) => p.name === 'account').value, 'Harbor & Pine Agency');
  for (const bad of ['A&B; DROP', "O'Brien", 'a<b>']) assert.equal((await ask('finance', { metric: 'booked_revenue', account: bad })).isError, true, bad);
});

test('pagination collects every page', async () => {
  const all = Array.from({ length: 120 }, (_, i) => ['FL' + i]);
  onQuery = (c) => {
    if (c.method === 'POST') return jres(200, table(['flight'], all.slice(0, 50), { rowCount: 120 }));
    const from = Number(c.query.get('offset'));
    return jres(200, { metadata: [{ name: 'flight' }], data: all.slice(from, from + 50) });
  };
  const r = (await ask('finance', { metric: 'pacing_pct' })).structuredContent;
  assert.deepEqual(r.rows.map((x) => x.flight), all.map((x) => x[0]));
  assert.equal(r.truncated, false);
  assert.deepEqual(queries().slice(1).map((c) => c.path + '?' + c.query), [QUERY + '/Q1/rows?offset=50&rowLimit=70', QUERY + '/Q1/rows?offset=100&rowLimit=20']);
});

test('rows are capped at 200 and flagged as truncated', async () => {
  onQuery = () => jres(200, table(['flight'], Array.from({ length: 201 }, (_, i) => ['FL' + i])));
  const r = (await ask('finance', { metric: 'pacing_pct' })).structuredContent;
  assert.equal(r.rows.length, 200);
  assert.equal(r.row_count, 200);
  assert.equal(r.truncated, true);
});

test('a running query is polled, and polling stops after 5 tries', async () => {
  onQuery = (c) => {
    if (c.method === 'POST') return jres(202, { status: { completionStatus: 'Running', queryId: 'Q1' } });
    if (c.path.endsWith('/rows')) return jres(200, { metadata: [{ name: 'flight' }], data: [['FL1']] });
    return jres(200, { completionStatus: 'Finished', queryId: 'Q1', rowCount: 1 });
  };
  assert.deepEqual((await ask('finance', { metric: 'pacing_pct' })).structuredContent.rows, [{ flight: 'FL1' }]);

  calls = [];
  onQuery = () => jres(200, { completionStatus: 'Running', queryId: 'Q1', status: { completionStatus: 'Running', queryId: 'Q1' } });
  const r = await ask('finance', { metric: 'pacing_pct' });
  assert.equal(r.isError, true);
  assert.match(r.content[0].text, /did not finish/);
  assert.equal(queries().length, 6); // the statement plus 5 polls
});

test('HTTP 429 is retried once, then reported', async () => {
  let n = 0;
  onQuery = () => (++n === 1 ? jres(429, {}, { 'retry-after': '0' }) : jres(200, table(['flight'], [['FL1']])));
  assert.equal((await ask('finance', { metric: 'pacing_pct' })).structuredContent.row_count, 1);
  n = 0;
  onQuery = () => (n++, jres(429, {}, { 'retry-after': '0' }));
  const r = await ask('finance', { metric: 'pacing_pct' });
  assert.equal(r.isError, true);
  assert.match(r.content[0].text, /429/);
  assert.equal(n, 2);
});

test('errors and logs carry no token, SQL or response body', async () => {
  const lines = [];
  const saved = console.log;
  console.log = (...a) => lines.push(a.join(' '));
  let r;
  try {
    await ask('finance', { metric: 'pacing_pct', account: 'Zebra Co' });
    onQuery = () => jres(403, { message: 'SELECT secret detail' });
    r = await ask('finance', { metric: 'pacing_pct' });
  } finally {
    console.log = saved;
  }
  assert.match(r.content[0].text, /needs Data 360 query access/);
  assert.doesNotMatch(r.content[0].text, /SELECT|secret|sf-token/);
  assert.deepEqual(lines.filter((l) => l.startsWith('{')).map((l) => JSON.parse(l)), [{ tool: 'ask_view_metrics', metric: 'pacing_pct', persona: 'finance', row_count: 2, source: 'sql', fallback: 'semantic_error' }]);
  assert.ok(lines.every((l) => !/sf-token|Zebra|SELECT/.test(l)));
});

test('flights whose delivery data stops before the as-of date are flagged', async () => {
  onQuery = () => jres(200, table(['flight', 'delivery_incomplete'], [['FL1', true]]));
  assert.match((await ask('finance', { metric: 'pacing_pct' })).structuredContent.notes[0], /understated/);
});

test('pipeline, win_rate and billed_vs_booked are seller-scoped by the view-rc account owner', async () => {
  for (const metric of ['pipeline', 'win_rate', 'billed_vs_booked']) {
    calls = [];
    const r = (await ask('seller', { metric })).structuredContent;
    assert.equal(r.scope, 'accounts owned by the signed-in user', metric);
    const sql = queries().at(-1).body.sql;
    assert.match(sql, /IN \(SELECT Id__c FROM "Account_ViewRC__dll" WHERE OwnerId__c = :owner_id\)/, metric);
    assert.deepEqual(r.rows, [{ flight: 'FL1' }], metric); // the mock returns only OWNER_1's rows when the owner clause is present
  }
});

test('finance and executive get the new metrics for all accounts, without an owner clause', async () => {
  for (const p of ['finance', 'executive']) {
    for (const metric of ['pipeline', 'win_rate', 'billed_vs_booked']) {
      calls = [];
      const r = (await ask(p, { metric })).structuredContent;
      assert.equal(r.scope, 'all accounts');
      assert.ok(queries().every((c) => !/owner_id/.test(c.body.sql)), p + ' ' + metric);
    }
  }
});

test('pipeline groups by stage or account; opportunity filters are bind parameters', async () => {
  await ask('finance', { metric: 'pipeline', group_by: 'stage', account: 'Zebra & Co', date_from: '2026-01-01', date_to: '2026-12-31' });
  const { sql, sqlParameters } = queries()[0].body;
  assert.match(sql, /op\.IsClosed__c = 'false'/);
  assert.match(sql, /GROUP BY op\.StageName__c/);
  for (const v of ['Zebra & Co', '2026-01-01', '2026-12-31']) {
    assert.ok(!sql.includes(v), v);
    assert.ok(sqlParameters.some((x) => x.value === v), v);
  }
  assert.match((await ask('finance', { metric: 'pipeline', group_by: 'flight' })).content[0].text, /pipeline can be grouped by: stage, account/);
  assert.match((await ask('finance', { metric: 'win_rate', flight: 'FL1' })).content[0].text, /flight is not supported for win_rate/);
});

test('quote_to_order_conversion and contract_value say "not available" without querying Salesforce', async () => {
  for (const metric of ['quote_to_order_conversion', 'contract_value']) {
    for (const p of ['seller', 'finance']) {
      calls = [];
      const r = (await ask(p, { metric })).structuredContent;
      assert.deepEqual(r.rows, []);
      assert.match(r.notes[0], /Not available yet.*does not mean zero/);
      assert.equal(calls.filter((c) => c.path.startsWith('/services/')).length, 0);
    }
  }
  assert.equal((await ask('finance', { metric: 'contract_value', account: 'X' })).isError, true);
});

test('buyers and the shared key still cannot call the new metrics', async () => {
  for (const auth of [as('buyer'), 'Bearer shared-test-key']) {
    const r = await mcp(auth, 'tools/call', { name: 'ask_view_metrics', arguments: { metric: 'pipeline' } });
    assert.equal(r.error.code, -32602);
  }
  assert.equal(queries().length, 0);
});
