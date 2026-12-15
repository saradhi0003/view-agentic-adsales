// ask_view_metrics through the semantic model, and the fallback to fixed SQL. No network: global.fetch is mocked.
// All identities, accounts and numbers below are fictional test data.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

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
const { semanticRows, gatewayRows, SEMANTIC_MODEL } = await import('../lib/semantic.js');

const QUERY = '/services/data/v64.0/ssot/query-sql';
const GATEWAY = '/services/data/v64.0/semantic-engine/gateway';
let calls;
let onGateway; // (body) => Response
const jres = (status, obj) => new Response(JSON.stringify(obj), { status });
// Gateway response with columns in alias order.
const gw = (rows) => {
  const cols = rows.length ? Object.keys(rows[0]) : ['x'];
  return jres(200, {
    status: 'SUCCESS',
    queryResults: {
      queryMetadata: { fields: Object.fromEntries(cols.map((c, i) => [c, { placeInOrder: i }])) },
      queryData: { rows: rows.map((r) => ({ values: cols.map((c) => r[c]) })) },
    },
  });
};
global.fetch = async (input, init = {}) => {
  const u = new URL(String(input));
  const body = typeof init.body === 'string' && init.body.startsWith('{') ? JSON.parse(init.body) : init.body;
  calls.push({ path: u.pathname, body });
  if (u.host === 'sb.test') {
    const who = (u.searchParams.get('email') || '').replace(/^eq\./, '').split('@')[0];
    if (u.pathname.startsWith('/auth/v1/admin/users/')) return jres(200, { id: 'x', email: u.pathname.split('/').pop() + '@example.test' });
    if (u.pathname === '/rest/v1/buyer_users') return jres(200, []);
    if (u.pathname === '/rest/v1/team_users') return jres(200, [{ display_name: who, persona: who, business_unit: null }]);
    return jres(200, []);
  }
  if (u.pathname === '/services/oauth2/token') return jres(200, { access_token: 'sf-token' });
  if (u.pathname === GATEWAY) return onGateway(body);
  if (u.pathname === QUERY) {
    if (/FROM "User_ViewRC__dll"/.test(body.sql)) return jres(200, { metadata: [{ name: 'id' }], data: [['OWNER_1']], status: { completionStatus: 'ResultsProduced', queryId: 'Q', rowCount: 1 } });
    return jres(200, { metadata: [{ name: 'from' }], data: [['sql']], status: { completionStatus: 'ResultsProduced', queryId: 'Q', rowCount: 1 } });
  }
  return jres(404, {});
};
beforeEach(() => {
  calls = [];
  onGateway = () => gw([{ booked_revenue: 100, orders: 2 }]);
  delete process.env.VIEW_METRICS_SEMANTIC;
});

async function ask(sub, args) {
  const req = { method: 'POST', url: '/mcp', headers: { authorization: 'Bearer ' + sign({ t: 'at', sub }, 3600), 'content-type': 'application/json' }, body: { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'ask_view_metrics', arguments: args } } };
  let out = '';
  await handler(req, { statusCode: 200, setHeader() {}, end(s) { out = s || ''; } });
  return JSON.parse(out).result;
}
const gatewayCalls = () => calls.filter((c) => c.path === GATEWAY);
const sqlCalls = () => calls.filter((c) => c.path === QUERY);
async function logged(fn) {
  const lines = [];
  const saved = console.log;
  console.log = (...a) => lines.push(a.join(' '));
  try {
    await fn();
  } finally {
    console.log = saved;
  }
  return lines.filter((l) => l.startsWith('{')).map((l) => JSON.parse(l));
}

test('finance and executive are answered from the saved semantic model, with no SQL', async () => {
  for (const p of ['finance', 'executive']) {
    calls = [];
    let r;
    const log = await logged(async () => (r = (await ask(p, { metric: 'booked_revenue' })).structuredContent));
    assert.deepEqual(r.rows, [{ booked_revenue: 100, orders: 2 }]);
    assert.equal(r.scope, 'all accounts');
    assert.equal(sqlCalls().length, 0);
    assert.equal(gatewayCalls()[0].body.semanticModelApiName, SEMANTIC_MODEL);
    assert.equal(log[0].source, 'semantic');
  }
});

test('the output shape is the same on both paths', async () => {
  const semantic = (await ask('finance', { metric: 'booked_revenue' })).structuredContent;
  onGateway = () => jres(500, {});
  const sql = (await ask('finance', { metric: 'booked_revenue' })).structuredContent;
  assert.deepEqual(Object.keys(semantic), Object.keys(sql));
});

test('a failing semantic query falls back to the fixed SQL, without leaking the error', async () => {
  for (const fail of [() => jres(500, { message: 'secret detail SELECT' }), () => jres(200, { unexpected: true }), () => { throw new Error('network down'); }]) {
    calls = [];
    onGateway = fail;
    let r;
    const log = await logged(async () => (r = await ask('finance', { metric: 'pacing_pct' })));
    assert.equal(r.isError, undefined);
    assert.deepEqual(r.structuredContent.rows, [{ from: 'sql' }]);
    assert.deepEqual(log, [{ tool: 'ask_view_metrics', metric: 'pacing_pct', persona: 'finance', row_count: 1, source: 'sql', fallback: 'semantic_error' }]);
    assert.doesNotMatch(JSON.stringify(r), /secret|network|SELECT/);
  }
});

test('VIEW_METRICS_SEMANTIC=off uses only the fixed SQL', async () => {
  process.env.VIEW_METRICS_SEMANTIC = 'off';
  const r = (await ask('finance', { metric: 'booked_revenue' })).structuredContent;
  assert.deepEqual(r.rows, [{ from: 'sql' }]);
  assert.equal(gatewayCalls().length, 0);
});

test('seller, sales_manager and ops never use the semantic path', async () => {
  for (const p of ['seller', 'sales_manager', 'ops']) {
    calls = [];
    await ask(p, { metric: 'pacing_pct' });
    assert.equal(gatewayCalls().length, 0, p);
    assert.ok(sqlCalls().every((c) => !/semantic/.test(c.body.sql)));
  }
});

test('filter values are typed literals in the structured query, never inside an expression string', async () => {
  const seen = [];
  onGateway = (body) => {
    seen.push(body);
    return gw([]);
  };
  await ask('finance', { metric: 'effective_cpm', account: 'Harbor & Pine Agency', product: 'CTV', flight: 'FL0001', date_from: '2026-01-02', date_to: '2026-03-04' });
  const q = JSON.stringify(seen.at(-1).structuredSemanticQuery);
  assert.ok(q.includes('"stringExpression":"Harbor & Pine Agency"'));
  assert.ok(q.includes('"stringExpression":"ADS_CTV_Impressions"'));
  assert.ok(q.includes('"dateExpression":{"year":2026,"month":1,"day":2}'));
  assert.doesNotMatch(q, /"expression":"[^"]*(Harbor|FL0001|CTV)/); // no formula text carries a value
});

// ---------- semanticRows: shaping and the overdue rule ----------
const stub = (...answers) => {
  const qs = [];
  const run = async (q) => {
    qs.push(q);
    return answers.shift() ?? [];
  };
  return { run, qs };
};

test('overdue AR asks the model for Is_Overdue_clc = true and orders the aging buckets', async () => {
  const { run, qs } = stub([
    { aging_bucket: '90+', overdue_amount: 5, invoices: 1 },
    { aging_bucket: '1-30', overdue_amount: 7, invoices: 2 },
    { aging_bucket: null, overdue_amount: 1, invoices: 1 },
  ]);
  const rows = await semanticRows('overdue_ar', { metric: 'overdue_ar' }, run);
  assert.deepEqual(rows, [{ aging_bucket: '1-30', overdue_amount: 7, invoices: 2 }, { aging_bucket: '90+', overdue_amount: 5, invoices: 1 }]);
  assert.deepEqual(qs[0].filter, { binaryPredicate: { leftExpression: { semanticField: { name: 'Is_Overdue_clc' } }, binaryOperator: 'BINARY_OPERATOR_EQUALS', rightExpression: { boolExpression: true } } });
  assert.deepEqual(qs[0].semanticContext, { timezone: { id: 'UTC' } });
});

test('the model defines overdue as unpaid AND due before today, in every overdue definition', () => {
  const add = JSON.parse(readFileSync(new URL('../../data360/semantic/additions.json', import.meta.url)));
  const defs = [...add.calculatedDimensions, ...add.calculatedMeasurements].filter((d) => /Overdue|Aging/.test(d.apiName));
  assert.ok(defs.length >= 8);
  for (const d of defs) {
    assert.match(d.expression, /IFNULL\(\[Invoice\]\.\[Inv_Status\], ''\) <> 'Paid' AND \[Invoice\]\.\[Inv_Due_Date\] < TODAY\(\)/, d.apiName);
    assert.doesNotMatch(d.expression, /'Overdue'/, d.apiName);
  }
});

test('overdue by account takes names only from keys that trace to exactly one account', async () => {
  const { run } = stub(
    [
      { k: 'A1', nm: 'One Co', n: 2 },
      { k: 'A2', nm: 'Two Co', n: 1 },
      { k: 'A2', nm: 'Other Co', n: 1 },
      { k: 'A3', nm: null, n: 1 },
    ],
    [
      { account_key: 'A3', overdue_amount: 10, b1: 10, b2: 0, b3: 0, b4: 0, invoices: 1, oldest: 5 },
      { account_key: 'A1', overdue_amount: 30, b1: 0, b2: 0, b3: 0, b4: 30, invoices: 2, oldest: 120 },
      { account_key: 'A2', overdue_amount: 30, b1: 30, b2: 0, b3: 0, b4: 0, invoices: 1, oldest: 9 },
    ],
  );
  const rows = await semanticRows('overdue_ar', { metric: 'overdue_ar', group_by: 'account' }, run);
  assert.deepEqual(rows.map((r) => [r.account_key, r.account]), [['A1', 'One Co'], ['A2', null], ['A3', null]]);
  assert.deepEqual(Object.keys(rows[0]), ['account_key', 'account', 'overdue_amount', '1-30', '31-60', '61-90', '90+', 'invoices', 'oldest_days_overdue']);
});

test('pacing rows: labels, rounding, as-of parameter and delivery_incomplete match the SQL rules', async () => {
  const day = (s) => Date.parse(s + 'T00:00:00Z') / 86400000;
  const { run, qs } = stub([
    { flight: 'F1', account: 'A', product: 'CTV', start_date: '2026-12-01', end_date: '2026-12-31', goal: 3100, delivered: 700, expected: 1000.4, pacing_pct: 69.99749, through: day('2026-12-10') },
    { flight: 'F2', account: 'A', product: 'CTV', start_date: '2027-01-01', end_date: '2027-01-31', goal: 100, delivered: null, expected: 0, pacing_pct: null, through: null },
    { flight: 'F3', account: 'B', product: 'Web', start_date: '2026-11-01', end_date: '2026-11-30', goal: 100, delivered: 120, expected: 100, pacing_pct: 120, through: day('2026-11-30') },
  ]);
  const rows = await semanticRows('pacing_pct', { metric: 'pacing_pct', as_of: '2026-12-10' }, run);
  assert.deepEqual(qs[0].parameters, [{ name: 'As_Of_Date', value: '2026-12-10' }]);
  assert.deepEqual(rows.map((r) => [r.flight, r.pacing_pct, r.label, r.delivered, r.expected, r.delivery_through, r.delivery_incomplete]), [
    ['F1', 70, 'behind', 700, 1000, '2026-12-10', false],
    ['F3', 120, 'ahead', 120, 100, '2026-11-30', false],
    ['F2', null, 'not_started', 0, 0, null, false],
  ]);
  const behind = await semanticRows('pacing_pct', { metric: 'pacing_pct', as_of: '2026-12-10', behind_only: true }, stub([{ flight: 'F1', expected: 10, pacing_pct: 50, delivered: 5 }, { flight: 'F3', expected: 10, pacing_pct: 95, delivered: 9.5 }]).run);
  assert.deepEqual(behind.map((r) => r.flight), ['F1']);
});

test('an account key filter is traced to its one name; an untraceable key matches nothing by name', async () => {
  const { run, qs } = stub([{ k: 'A005', nm: 'Bluepeak Media', n: 1 }], [{ booked_revenue: 9, orders: 1 }]);
  await semanticRows('booked_revenue', { metric: 'booked_revenue', account: 'a005' }, run);
  const f = JSON.stringify(qs[1].filter);
  assert.ok(f.includes('"stringExpression":"a005"'));
  assert.ok(f.includes('"stringExpression":"Bluepeak Media"'));
});

test('too many groups, or a bad response, is an error (so the SQL path answers)', async () => {
  await assert.rejects(semanticRows('booked_revenue', { metric: 'booked_revenue', group_by: 'account' }, async () => Array.from({ length: 1000 }, () => ({}))), /too large/);
  assert.throws(() => gatewayRows({}), /unexpected response/);
  await assert.rejects(semanticRows('margin', {}, async () => []), /no semantic definition/);
});

test('gateway text values are un-escaped: "&amp;" comes back as "&"', () => {
  const body = { queryResults: { queryMetadata: { fields: { a: { placeInOrder: 0 }, n: { placeInOrder: 1 } } }, queryData: { rows: [{ values: ['Harbor &amp; Pine &lt;Agency&gt;', 5] }] } } };
  assert.deepEqual(gatewayRows(body), [{ a: 'Harbor & Pine <Agency>', n: 5 }]);
});

test('pipeline, win_rate and billed_vs_booked semantic rows match the SQL column order and filters', async () => {
  const p = stub([{ stage: 'Proposal', pipeline_amount: 10, open_opportunities: 2 }, { stage: 'Qualify', pipeline_amount: 30, open_opportunities: 0 }, { stage: 'Negotiate', pipeline_amount: 20, open_opportunities: 1 }]);
  const pr = await semanticRows('pipeline', { metric: 'pipeline', group_by: 'stage', account: 'Harbor & Pine Agency' }, p.run);
  assert.deepEqual(pr, [{ stage: 'Negotiate', pipeline_amount: 20, open_opportunities: 1 }, { stage: 'Proposal', pipeline_amount: 10, open_opportunities: 2 }]);
  const f = JSON.stringify(p.qs[0].filter);
  assert.ok(f.includes('"stringExpression":"Harbor & Pine Agency"') && f.includes('Opp_Is_Closed'));

  const w = await semanticRows('win_rate', { metric: 'win_rate' }, stub([{ won: 151, closed: 261, win_rate_pct: 57.854406, won_amount: 5 }]).run);
  assert.deepEqual(w, [{ won: 151, closed: 261, win_rate_pct: 57.85, won_amount: 5 }]);

  const b = await semanticRows('billed_vs_booked', { metric: 'billed_vs_booked', group_by: 'account' }, stub([{ account: 'A', booked: 100, billed: null, billed_pct: null, orders: 1 }, { account: 'B', booked: 300, billed: 150, billed_pct: 50, orders: 2 }]).run);
  assert.deepEqual(b, [{ account: 'B', booked: 300, billed: 150, billed_pct: 50, orders: 2 }, { account: 'A', booked: 100, billed: 0, billed_pct: 0, orders: 1 }]);
});
