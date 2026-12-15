#!/usr/bin/env node
// Semantic model View_Ad_Sales_Semantic (view-af): dry-run, apply and verify the additive changes in
// data360/semantic/additions.json with the documented Tableau Semantics Authoring and Semantic Query APIs.
//
//   node scripts/data360/semantic_model.mjs dry-run   live model + additions sent INLINE with each query (nothing saved);
//                                                     every metric case must match the fixed SQL, or exit 1
//   node scripts/data360/semantic_model.mjs apply     runs dry-run first; only if it passes, POSTs the missing additions
//                                                     (create only: never deletes or edits an existing definition)
//   node scripts/data360/semantic_model.mjs verify    GET .../validate, then the same cases against the SAVED model
//
// Why not `sf project deploy --dry-run`: this org's Metadata API has no semantic-model type (checked with
// `sf org list metadata-types` at API 64.0-68.0), so the Authoring API is the only supported write path. The inline
// query is its dry run: the server compiles and runs the exact proposed model without persisting it.
//
// Auth: every HTTP call goes through `sf api request rest -o <alias>`, so no token is read or printed here.
// Read-only against data: the only writes are the Authoring API POSTs in `apply`.
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const ORG = process.env.SF_ORG_ALIAS || 'view-af';
const V = 'v64.0';
const ADD = JSON.parse(readFileSync(join(ROOT, 'data360/semantic/additions.json'), 'utf8'));
const MODEL_PATH = `/services/data/${V}/ssot/semantic/models/${ADD.model}`;
const tmp = mkdtempSync(join(tmpdir(), 'semantic-'));
let n = 0;

// ---------- transport: sf CLI ----------
function sfRest(path, method = 'GET', body) {
  const args = ['api', 'request', 'rest', path, '--method', method, '-o', ORG];
  if (body !== undefined) {
    const f = join(tmp, 'b' + n++ + '.json');
    writeFileSync(f, typeof body === 'string' ? body : JSON.stringify(body));
    args.push('--body', '@' + f);
  }
  let out;
  let ok = true;
  try {
    out = execFileSync('sf', args, { stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1 << 28 }).toString();
  } catch (e) {
    ok = false;
    out = String(e.stdout || '');
  }
  let json = null;
  try {
    json = out.trim() ? JSON.parse(out) : null;
  } catch {
    ok = false;
  }
  if (Array.isArray(json) && json[0] && json[0].errorCode) ok = false;
  return { ok, json, text: out };
}
// metrics.js and semantic.js use fetch; route it through the CLI.
globalThis.fetch = async (url, init = {}) => {
  const path = String(url).replace(/^https:\/\/cli\.invalid/, '');
  const r = sfRest(path, init.method || 'GET', init.body);
  return new Response(r.text || '{}', { status: r.ok ? 200 : 400 });
};
const { askViewMetrics } = await import(join(ROOT, 'buyer-connector/lib/metrics.js'));
const { semanticRows, gatewayRows, gatewayRunner } = await import(join(ROOT, 'buyer-connector/lib/semantic.js'));
const CTX = { domain: 'https://cli.invalid', token: 'cli', apiVersion: V };

// ---------- additions -> API shapes ----------
const dimension = (d) => ({ isVisible: true, displayCategory: 'Discrete', sortOrder: 'Ascending', ...d });
const measurement = (m) => ({ isVisible: true, displayCategory: 'Continuous', directionality: 'Up', sortOrder: 'Ascending', ...m });
export function pieces() {
  return {
    dataObjects: ADD.dataObjects.map((o) => ({ ...o, semanticDimensions: o.semanticDimensions.map(dimension), semanticMeasurements: o.semanticMeasurements.map(measurement) })),
    relationships: ADD.relationships.map((r) => ({
      apiName: r.apiName,
      label: r.label,
      leftSemanticDefinitionApiName: r.left,
      rightSemanticDefinitionApiName: r.right,
      joinType: 'Auto',
      cardinality: 'ManyToOne',
      isEnabled: true,
      criteria: [{ leftSemanticFieldApiName: r.leftField, rightSemanticFieldApiName: r.rightField, joinOperator: 'Equals', leftFieldType: 'TableField', rightFieldType: 'TableField' }],
    })),
    parameters: ADD.parameters,
    calculatedDimensions: ADD.calculatedDimensions.map((d) => ({ displayCategory: 'Discrete', isVisible: true, ...d })),
    calculatedMeasurements: ADD.calculatedMeasurements.map((m) => ({ dataType: 'Number', aggregationType: 'UserAgg', displayCategory: 'Continuous', isVisible: true, ...m })),
  };
}
const KEYS = {
  dataObjects: ['semanticDataObjects', 'data-objects'],
  relationships: ['semanticRelationships', 'relationships'],
  parameters: ['semanticParameters', 'parameters'],
  calculatedDimensions: ['semanticCalculatedDimensions', 'calculated-dimensions'],
  calculatedMeasurements: ['semanticCalculatedMeasurements', 'calculated-measurements'],
};
function liveModel() {
  const r = sfRest(MODEL_PATH);
  if (!r.ok || !r.json || r.json.apiName !== ADD.model) throw new Error('could not read ' + ADD.model);
  return r.json;
}
function missing(live) {
  const p = pieces();
  const out = {};
  for (const [k, [modelKey]] of Object.entries(KEYS)) {
    const have = new Set((live[modelKey] || []).map((x) => x.apiName));
    out[k] = p[k].filter((x) => !have.has(x.apiName));
  }
  return out;
}
// Reads of a saved model return text HTML-escaped (a formula's "<>" comes back as "&lt;&gt;"); undo that before reusing it.
const ENT = { '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'", '&#x27;': "'", '&amp;': '&' };
const unescapeDeep = (v) =>
  typeof v === 'string'
    ? v.replace(/&(lt|gt|quot|#39|#x27|amp);/g, (x) => ENT[x])
    : Array.isArray(v)
      ? v.map(unescapeDeep)
      : v && typeof v === 'object'
        ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, unescapeDeep(x)]))
        : v;
function withAdditions(live) {
  const m = unescapeDeep(structuredClone(live));
  const add = missing(live);
  for (const [k, [modelKey]] of Object.entries(KEYS)) m[modelKey] = [...(m[modelKey] || []), ...add[k]];
  return m;
}

// ---------- cases ----------
const CASES = [
  ['booked_revenue', {}],
  ['booked_revenue', { group_by: 'account' }],
  ['booked_revenue', { account: 'Bluepeak Media' }],
  ['booked_revenue', { account: 'a005' }],
  ['booked_revenue', { account: 'Harbor & Pine Agency', group_by: 'account' }],
  ['booked_revenue', { date_from: '2026-06-01', date_to: '2026-12-31', group_by: 'account' }],
  ['pacing_pct', {}],
  ['pacing_pct', { as_of: '2026-12-06' }],
  ['pacing_pct', { behind_only: true }],
  ['pacing_pct', { account: 'A005' }],
  ['pacing_pct', { product: 'CTV' }],
  ['pacing_pct', { flight: 'fl0110', as_of: '2026-11-15' }],
  ['pacing_pct', { date_from: '2026-11-01', date_to: '2026-12-31' }],
  ['overdue_ar', {}],
  ['overdue_ar', { group_by: 'account' }],
  ['overdue_ar', { account: 'A016' }],
  ['overdue_ar', { account: 'Polar Outdoor Gear', group_by: 'account' }],
  ['overdue_ar', { date_from: '2026-01-01', date_to: '2026-06-30', group_by: 'aging_bucket' }],
  ['sell_through', {}],
  ['sell_through', { group_by: 'product' }],
  ['sell_through', { product: 'ctv' }],
  ['sell_through', { date_from: '2026-12-14', group_by: 'product' }],
  ['effective_cpm', {}],
  ['effective_cpm', { group_by: 'account' }],
  ['effective_cpm', { group_by: 'flight' }],
  ['effective_cpm', { group_by: 'product' }],
  ['effective_cpm', { product: 'CTV', group_by: 'flight' }],
  ['effective_cpm', { account: 'Bluepeak Media', date_from: '2026-11-01', date_to: '2026-11-30' }],
  ['pipeline', {}],
  ['pipeline', { group_by: 'stage' }],
  ['pipeline', { group_by: 'account' }],
  ['pipeline', { date_from: '2026-12-01', date_to: '2027-03-31', group_by: 'stage' }],
  ['win_rate', {}],
  ['win_rate', { group_by: 'account' }],
  ['win_rate', { date_from: '2026-01-01', date_to: '2026-06-30' }],
  ['billed_vs_booked', {}],
  ['billed_vs_booked', { group_by: 'account' }],
  ['billed_vs_booked', { account: 'A005' }],
  ['billed_vs_booked', { date_from: '2026-06-01', group_by: 'account' }],
];

const same = (a, b) => {
  if (typeof a === 'number' && typeof b === 'number') return Math.abs(a - b) <= 1e-6 * Math.max(1, Math.abs(a), Math.abs(b));
  if (a === null || b === null || typeof a !== 'object') return a === b || (a !== null && b !== null && String(a) === String(b));
  const ka = Object.keys(a);
  const kb = Object.keys(b);
  return ka.length === kb.length && ka.every((k, i) => k === kb[i] && same(a[k], b[k]));
};

async function compare(run, label) {
  const today = new Date().toISOString().slice(0, 10);
  const who = { email: 'dry-run@example.invalid', team: { persona: 'finance' } };
  let bad = 0;
  const report = [];
  const only = process.argv[3];
  for (const [metric, filters] of CASES.filter(([m]) => !only || m === only)) {
    const args = { metric, ...filters };
    if (metric === 'pacing_pct' && !args.as_of) args.as_of = today;
    process.env.VIEW_METRICS_SEMANTIC = 'off';
    const quiet = console.log;
    console.log = () => {};
    let sqlRows;
    try {
      sqlRows = (await askViewMetrics(args, who, { domain: CTX.domain, getToken: async () => 'cli' })).rows;
    } finally {
      console.log = quiet;
    }
    let semRows;
    let err;
    try {
      semRows = await semanticRows(metric, args, run);
    } catch (e) {
      err = e.message;
    }
    const ok = !err && sqlRows.length === semRows.length && sqlRows.every((r, i) => same(r, semRows[i]));
    if (!ok) bad++;
    report.push({ metric, filters, ok, sql_rows: sqlRows.length, semantic_rows: semRows ? semRows.length : null, ...(err ? { error: err.slice(0, 300) } : {}) });
    if (!ok && !err) {
      const i = semRows.findIndex((r, j) => !same(sqlRows[j], r));
      report[report.length - 1].first_diff = { sql: sqlRows[i] ?? sqlRows[semRows.length], semantic: semRows[i] };
    }
  }
  console.log(JSON.stringify({ check: label, cases: report.length, passed: report.length - bad, report }, null, 1));
  return bad === 0;
}

// Billed measures queried ALONE (no order filter), the way a skill or dashboard would: must match the SQL split of
// invoices with and without a matching insertion order.
async function billedLinkCheck(run, label) {
  const sql = sfRest(`/services/data/${V}/ssot/query-sql`, 'POST', {
    sql:
      'SELECT SUM(CASE WHEN o."View_Key_c__c" IS NOT NULL THEN i.amount__c END) AS linked, ' +
      'SUM(CASE WHEN o."View_Key_c__c" IS NULL THEN i.amount__c END) AS unlinked ' +
      'FROM "ViewAdEngine_invoice_B990B332__dll" i LEFT JOIN "Insertion_Order_c_devsaradhi__dlm" o ON i.insertion_order_key__c = o."View_Key_c__c"',
  });
  const [linked, unlinked] = sql.json?.data?.[0] || [];
  const f = (name, alias) => ({ expression: { semanticField: { name } }, alias, semanticAggregationMethod: 'SEMANTIC_AGGREGATION_METHOD_USER_AGG' });
  let sem;
  let err;
  try {
    const [r] = await run({ fields: [f('Billed_On_Orders_clc', 'linked'), f('Billed_Amount_clc', 'all')] });
    sem = { linked: Number(r.linked), unlinked: Number(r.all) - Number(r.linked) };
  } catch (e) {
    err = e.message;
  }
  const ok = !err && same(Number(sem.linked), Number(linked)) && Math.abs(sem.unlinked - Number(unlinked)) < 0.01;
  console.log(JSON.stringify({ check: label + ' / billed link split', ok, sql: { linked, unlinked }, semantic: sem ?? null, ...(err ? { error: err.slice(0, 300) } : {}) }));
  return ok;
}

function inlineRunner(model) {
  return async (structuredSemanticQuery) => {
    const r = sfRest(`/services/data/${V}/semantic-engine/gateway`, 'POST', { semanticModel: model, structuredSemanticQuery });
    if (!r.ok) throw new Error('inline semantic query failed: ' + (r.text || '').slice(0, 400));
    return gatewayRows(r.json);
  };
}

async function dryRun() {
  const live = liveModel();
  const add = missing(live);
  console.log(JSON.stringify({ dry_run: ADD.model, to_add: Object.fromEntries(Object.entries(add).map(([k, v]) => [k, v.map((x) => x.apiName)])) }));
  const run = inlineRunner(withAdditions(live));
  const a = await compare(run, 'dry-run (inline model, not saved)');
  const b = await billedLinkCheck(run, 'dry-run');
  return a && b;
}

async function apply() {
  if (!(await dryRun())) {
    console.error('dry-run failed: nothing applied');
    process.exit(1);
  }
  const add = missing(liveModel());
  for (const [k, [, sub]] of Object.entries(KEYS)) {
    for (const item of add[k]) {
      const r = sfRest(MODEL_PATH + '/' + sub, 'POST', item);
      console.log(JSON.stringify({ create: sub, apiName: item.apiName, ok: r.ok, ...(r.ok ? {} : { error: (r.text || '').slice(0, 600) }) }));
      if (!r.ok) {
        console.error('stopped at the first failed create; everything before it was created and is kept');
        process.exit(1);
      }
    }
  }
}

async function verify() {
  const v = sfRest(MODEL_PATH + '/validate');
  console.log(JSON.stringify({ validate: v.ok, result: v.json }).slice(0, 2000));
  const left = missing(liveModel());
  const pending = Object.values(left).flat().map((x) => x.apiName);
  if (pending.length) console.log(JSON.stringify({ not_yet_in_saved_model: pending }));
  const ok = (await compare(gatewayRunner(CTX), 'verify (saved model)')) & (await billedLinkCheck(gatewayRunner(CTX), 'verify'));
  if (!v.ok || !ok || pending.length) process.exit(1);
}

const mode = process.argv[2];
if (mode === 'dry-run') process.exit((await dryRun()) ? 0 : 1);
else if (mode === 'apply') await apply();
else if (mode === 'verify') await verify();
else {
  console.error('usage: semantic_model.mjs dry-run | apply | verify');
  process.exit(2);
}
