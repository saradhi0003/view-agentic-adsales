// ask_view_metrics: read-only View metrics from Data 360 (view-af), for internal team sign-ins only.
// Callers pick a named metric and filters; they never send SQL. Each metric has fixed SQL here, filter values travel as
// bind parameters, and the persona scope is added in code before anything is queried.
//
// Finance and executive read through the Data 360 semantic model first (lib/semantic.js); if that query fails for any
// reason, the same request runs as the fixed SQL below, so the answer and its shape never depend on the semantic path.
// Set VIEW_METRICS_SEMANTIC=off to use only the fixed SQL.
//
// Seller scope follows ViewAccessScope.cls: accounts whose owner is the signed-in user, in Account_ViewRC. It fails
// closed: where a source has no ID link to those accounts, the seller gets no rows and a note saying why. Accounts are
// never matched by name across orgs, because a shared name does not prove ownership.

import { semanticRows, gatewayRunner } from './semantic.js';

export const API_VERSION = 'v64.0';
export const ROW_CAP = 200;
const POLL_TRIES = 5;
const POLL_MS = 500;
const MAX_RETRY_WAIT_S = 5;

// Names confirmed in view-af on 2026-12-14. The *_ViewRC__dlm names in data360/view-semantic-model.yaml do not exist there.
const T = {
  viewRcAccount: '"Account_ViewRC__dll"',
  viewRcUser: '"User_ViewRC__dll"',
  account: '"Account_devsaradhi__dll"',
  order: '"Insertion_Order_c_devsaradhi__dlm"',
  flight: '"Flight_c_devsaradhi__dlm"',
  delivery: '"AdServer_Delivery_Daily__dlm"',
  invoice: '"ViewAdEngine_invoice_B990B332__dll"',
  opportunity: '"Opportunity_ViewRC__dll"',
  avails: '"ViewAdEngine_view_avail_forecas_F4F11EE9__dll"',
  placement: '"ViewAdEngine_view_placement_3C47E1A4__dll"',
};

export const METRICS_TOOL = {
  name: 'ask_view_metrics',
  title: 'View metrics (read-only)',
  description:
    'For internal View business users: read one governed metric from Data 360 (View ad sales, fictional demo). Metrics: booked_revenue, pacing_pct, ' +
    'overdue_ar, sell_through, effective_cpm, pipeline, win_rate, billed_vs_booked, quote_to_order_conversion, contract_value. Results follow the signed-in persona\'s account scope. Read the returned definition and notes before ' +
    'quoting numbers: empty rows with a note mean "not available", not zero.',
  inputSchema: {
    type: 'object',
    properties: {
      metric: {
        type: 'string',
        enum: ['booked_revenue', 'pacing_pct', 'overdue_ar', 'sell_through', 'effective_cpm', 'pipeline', 'win_rate', 'billed_vs_booked', 'quote_to_order_conversion', 'contract_value'],
      },
      account: { type: 'string', description: 'Account key (e.g. A005) or exact account name, e.g. Harbor & Pine Agency. Optional.' },
      flight: { type: 'string', description: 'Flight key, e.g. FL0110. Optional. pacing_pct and effective_cpm only.' },
      product: { type: 'string', description: 'Product code, e.g. CTV. Optional. pacing_pct, effective_cpm and sell_through only.' },
      date_from: { type: 'string', description: 'YYYY-MM-DD. Optional.' },
      date_to: { type: 'string', description: 'YYYY-MM-DD. Optional.' },
      as_of: { type: 'string', description: 'YYYY-MM-DD for pacing. Default today.' },
      behind_only: { type: 'boolean', description: 'pacing_pct only: return flights under 90%.' },
      group_by: {
        type: 'string',
        enum: ['account', 'flight', 'product', 'aging_bucket', 'stage'],
        description:
          'booked_revenue: account. pacing_pct: flight. overdue_ar: aging_bucket or account. sell_through: product. effective_cpm: account, flight or product. ' +
          'pipeline: stage or account. win_rate: account. billed_vs_booked: account.',
      },
    },
    required: ['metric'],
    additionalProperties: false,
  },
  annotations: { readOnlyHint: true },
};

// ---------- fixed SQL ----------
// Account keys exist only on invoices. A key gets a name only through IDs: invoice -> its order -> the order's bill-to account.
const KEY_NAMES =
  `SELECT i.bill_to_account_key__c AS k, MIN(a.Name__c) AS nm FROM ${T.invoice} i ` +
  `JOIN ${T.order} o ON o.View_Key_c__c = i.insertion_order_key__c JOIN ${T.account} a ON a.Id__c = o.Bill_To_Account_c__c ` +
  'GROUP BY i.bill_to_account_key__c HAVING COUNT(DISTINCT a.Name__c) = 1';
const accountIs = `(LOWER(a.Name__c) = LOWER(:account) OR a.Name__c IN (SELECT nm FROM key_names WHERE LOWER(k) = LOWER(:account)))`;
const productIs = "LOWER(f.Product_Code_c__c) IN (LOWER(:product), LOWER('ADS_' || :product || '_Impressions'))";
const ownedBy = (col) => `${col} IN (SELECT Id__c FROM ${T.viewRcAccount} WHERE OwnerId__c = :owner_id)`;
const date = (x) => `CAST(${x} AS DATE)`;
const where = (parts) => (parts.length ? ' WHERE ' + parts.join(' AND ') : '');
const LIMIT = ' LIMIT ' + (ROW_CAP + 1); // one extra row shows that the result was cut

// Conditions shared by the two flight-based metrics.
function flightFilters(a, seller) {
  const w = ["f.IsDeleted__c = 'false'"];
  if (seller) w.push(ownedBy('f.Account_c__c'));
  if (a.account) w.push(accountIs);
  if (a.flight) w.push('LOWER(f.View_Key_c__c) = LOWER(:flight)');
  if (a.product) w.push(productIs);
  return w;
}

const METRICS = {
  booked_revenue: {
    filters: ['account', 'date_from', 'date_to'],
    groups: ['account'],
    sellerScoped: true,
    definition: 'Sum of Total Amount on activated insertion orders. date_from/date_to filter on the order effective date. Not available by product: flight lines do not add up to order totals.',
    sql(a, seller) {
      const w = ["o.IsDeleted__c = 'false'", "o.Status_c__c = 'Activated'"];
      if (seller) w.push(ownedBy('o.Account_c__c'));
      if (a.account) w.push(accountIs);
      if (a.date_from) w.push(`${date('o.Effective_Date_c__c')} >= ${date(':date_from')}`);
      if (a.date_to) w.push(`${date('o.Effective_Date_c__c')} <= ${date(':date_to')}`);
      const by = a.group_by === 'account';
      return (
        `WITH key_names AS (${KEY_NAMES}) SELECT ${by ? 'a.Name__c AS account, ' : ''}SUM(o.Total_Amount_c__c) AS booked_revenue, COUNT(*) AS orders ` +
        `FROM ${T.order} o LEFT JOIN ${T.account} a ON a.Id__c = o.Account_c__c${where(w)}` +
        (by ? ' GROUP BY a.Name__c ORDER BY booked_revenue DESC, account' : ' HAVING COUNT(*) > 0') + LIMIT
      );
    },
  },

  pacing_pct: {
    filters: ['account', 'flight', 'product', 'date_from', 'date_to', 'as_of', 'behind_only'],
    groups: ['flight'],
    sellerScoped: true,
    definition: 'Delivered impressions / expected impressions to date x 100, where expected = goal x elapsed days / total days (inclusive), as of as_of. Behind is under 90%, ahead is over 110%. date_from/date_to keep flights running in that range.',
    sql(a, seller) {
      const w = flightFilters(a, seller);
      if (a.date_from) w.push(`${date('f.End_Date_c__c')} >= ${date(':date_from')}`);
      if (a.date_to) w.push(`${date('f.Start_Date_c__c')} <= ${date(':date_to')}`);
      const start = date('f.Start_Date_c__c');
      const end = date('f.End_Date_c__c');
      const asOf = date(':as_of');
      return (
        `WITH key_names AS (${KEY_NAMES}), d AS (SELECT flight_id__c AS k, SUM(impressions__c) AS delivered, MAX(${date('delivery_date__c')}) AS through ` +
        `FROM ${T.delivery} WHERE ${date('delivery_date__c')} <= ${asOf} GROUP BY flight_id__c), ` +
        'p AS (SELECT f.View_Key_c__c AS flight, a.Name__c AS account, f.Product_Code_c__c AS product, ' +
        `${start} AS start_date, ${end} AS end_date, f.Goal_Impressions_c__c AS goal, COALESCE(d.delivered, 0) AS delivered, ` +
        `CASE WHEN ${asOf} < ${start} THEN 0 ELSE CAST(f.Goal_Impressions_c__c AS DOUBLE PRECISION) * (LEAST(${asOf}, ${end}) - ${start} + 1) / (${end} - ${start} + 1) END AS expected, ` +
        `d.through AS delivery_through, (${asOf} >= ${start} AND (d.through IS NULL OR d.through < LEAST(${asOf}, ${end}))) AS delivery_incomplete ` +
        `FROM ${T.flight} f LEFT JOIN ${T.account} a ON a.Id__c = f.Account_c__c LEFT JOIN d ON d.k = f.View_Key_c__c${where(w)}) ` +
        'SELECT flight, account, product, start_date, end_date, goal, delivered, ROUND(expected) AS expected, ' +
        'CASE WHEN expected > 0 THEN ROUND(CAST(delivered / expected * 100 AS NUMERIC(18, 6)), 2) END AS pacing_pct, ' +
        "CASE WHEN expected IS NULL OR expected <= 0 THEN 'not_started' WHEN delivered / expected < 0.9 THEN 'behind' WHEN delivered / expected > 1.1 THEN 'ahead' ELSE 'on_track' END AS label, " +
        'delivery_through, delivery_incomplete FROM p' +
        (a.behind_only ? ' WHERE CASE WHEN expected > 0 THEN delivered / expected < 0.9 ELSE FALSE END' : '') +
        ' ORDER BY pacing_pct ASC NULLS LAST, flight' + LIMIT
      );
    },
    notes: (rows) =>
      rows.some((r) => r.delivery_incomplete === true)
        ? ['Some flights have no delivery data up to the as-of date (delivery_incomplete = true; see delivery_through), so their pacing is understated. Use as_of equal to delivery_through for a like-for-like figure.']
        : [],
  },

  overdue_ar: {
    filters: ['account', 'date_from', 'date_to'],
    groups: ['aging_bucket', 'account'],
    sellerScoped: false,
    definition: 'Sum of invoice amount where status is not Paid AND due date is before today (an invoice due today or later is never overdue, whatever its status field says), by days past due: 1-30, 31-60, 61-90, 90+ (91 or more). date_from/date_to filter on the due date; leave them out for total overdue AR. Accounts are the bill-to account key, with a name where one can be traced.',
    sql(a) {
      const w = [`${date('i.due_date__c')} < ${date(':today')}`, "COALESCE(i.status__c, '') <> 'Paid'"];
      if (a.account) w.push('(LOWER(i.bill_to_account_key__c) = LOWER(:account) OR LOWER(n.nm) = LOWER(:account))');
      if (a.date_from) w.push(`${date('i.due_date__c')} >= ${date(':date_from')}`);
      if (a.date_to) w.push(`${date('i.due_date__c')} <= ${date(':date_to')}`);
      const head =
        `WITH key_names AS (${KEY_NAMES}), o AS (SELECT i.bill_to_account_key__c AS account_key, n.nm AS account, i.amount__c AS amount, ` +
        `${date(':today')} - ${date('i.due_date__c')} AS days FROM ${T.invoice} i LEFT JOIN key_names n ON n.k = i.bill_to_account_key__c${where(w)}) `;
      if (a.group_by === 'account') {
        const bucket = (cond, name) => `SUM(CASE WHEN ${cond} THEN amount ELSE 0 END) AS "${name}"`;
        return (
          head + 'SELECT account_key, account, SUM(amount) AS overdue_amount, ' +
          [bucket('days <= 30', '1-30'), bucket('days BETWEEN 31 AND 60', '31-60'), bucket('days BETWEEN 61 AND 90', '61-90'), bucket('days > 90', '90+')].join(', ') +
          ', COUNT(*) AS invoices, MAX(days) AS oldest_days_overdue FROM o GROUP BY account_key, account ORDER BY overdue_amount DESC, account_key' + LIMIT
        );
      }
      return (
        head + "SELECT CASE WHEN days <= 30 THEN '1-30' WHEN days <= 60 THEN '31-60' WHEN days <= 90 THEN '61-90' ELSE '90+' END AS aging_bucket, " +
        'SUM(amount) AS overdue_amount, COUNT(*) AS invoices FROM o GROUP BY 1 ORDER BY MIN(days)' + LIMIT
      );
    },
  },

  sell_through: {
    filters: ['product', 'date_from', 'date_to'],
    groups: ['product'],
    sellerScoped: false,
    definition: '(Booked + held) / forecast impressions x 100 from the avails forecast feed. Product is the placement surface (CTV, Web, App). Covers only the forecast dates returned in first_date/last_date.',
    sql(a) {
      const w = [];
      if (a.product) w.push('LOWER(p.Surface__c) = LOWER(:product)');
      if (a.date_from) w.push(`${date('v.Date__c')} >= ${date(':date_from')}`);
      if (a.date_to) w.push(`${date('v.Date__c')} <= ${date(':date_to')}`);
      const by = a.group_by === 'product';
      return (
        `SELECT ${by ? 'p.Surface__c AS product, ' : ''}SUM(v.Booked__c) AS booked, SUM(v.Held__c) AS held, SUM(v.ForecastImps__c) AS forecast_impressions, ` +
        'ROUND(CAST((SUM(v.Booked__c) + SUM(v.Held__c)) * 100.0 / NULLIF(SUM(v.ForecastImps__c), 0) AS NUMERIC(18, 6)), 2) AS sell_through_pct, ' +
        `MIN(${date('v.Date__c')}) AS first_date, MAX(${date('v.Date__c')}) AS last_date ` +
        `FROM ${T.avails} v LEFT JOIN ${T.placement} p ON p.PlacementId__c = v.PlacementId__c${where(w)}` +
        (by ? ' GROUP BY p.Surface__c ORDER BY product' : ' HAVING COUNT(*) > 0') + LIMIT
      );
    },
  },

  effective_cpm: {
    filters: ['account', 'flight', 'product', 'date_from', 'date_to'],
    groups: ['account', 'flight', 'product'],
    sellerScoped: true,
    definition: 'Delivered spend / delivered impressions x 1000. date_from/date_to filter on the delivery date.',
    sql(a, seller) {
      const w = flightFilters(a, seller);
      if (a.date_from) w.push(`${date('d.delivery_date__c')} >= ${date(':date_from')}`);
      if (a.date_to) w.push(`${date('d.delivery_date__c')} <= ${date(':date_to')}`);
      const col = { account: 'a.Name__c', flight: 'f.View_Key_c__c', product: 'f.Product_Code_c__c' }[a.group_by];
      return (
        `WITH key_names AS (${KEY_NAMES}) SELECT ${col ? `${col} AS ${a.group_by}, ` : ''}SUM(d.spend__c) AS delivered_spend, SUM(d.impressions__c) AS delivered_impressions, ` +
        'ROUND(CAST(SUM(d.spend__c) * 1000.0 / NULLIF(SUM(d.impressions__c), 0) AS NUMERIC(18, 6)), 2) AS effective_cpm ' +
        `FROM ${T.delivery} d JOIN ${T.flight} f ON f.View_Key_c__c = d.flight_id__c LEFT JOIN ${T.account} a ON a.Id__c = f.Account_c__c${where(w)}` +
        (col ? ` GROUP BY ${col} ORDER BY ${a.group_by}` : ' HAVING COUNT(*) > 0') + LIMIT
      );
    },
  },

  // ---- view-rc CRM (opportunities stream from view-rc; ownership is the view-rc account owner) ----
  pipeline: {
    filters: ['account', 'date_from', 'date_to'],
    groups: ['stage', 'account'],
    sellerScoped: true,
    definition: 'Sum of Amount on open (not closed), non-deleted view-rc opportunities, with their count. date_from/date_to filter on the close date. Account is the view-rc account name.',
    sql(a, seller) {
      const w = ["op.IsDeleted__c = 'false'", "op.IsClosed__c = 'false'", ...oppFilters(a, seller)];
      const col = { stage: 'op.StageName__c', account: 'ra.Name__c' }[a.group_by];
      return (
        `SELECT ${col ? `${col} AS ${a.group_by}, ` : ''}SUM(op.Amount__c) AS pipeline_amount, COUNT(*) AS open_opportunities ` +
        `FROM ${T.opportunity} op LEFT JOIN ${T.viewRcAccount} ra ON ra.Id__c = op.AccountId__c${where(w)}` +
        (col ? ` GROUP BY ${col} ORDER BY pipeline_amount DESC, ${a.group_by}` : ' HAVING COUNT(*) > 0') + LIMIT
      );
    },
  },

  win_rate: {
    filters: ['account', 'date_from', 'date_to'],
    groups: ['account'],
    sellerScoped: true,
    definition: 'Closed-won / closed view-rc opportunities x 100 (by count), with won amount. date_from/date_to filter on the close date.',
    sql(a, seller) {
      const w = ["op.IsDeleted__c = 'false'", "op.IsClosed__c = 'true'", ...oppFilters(a, seller)];
      const by = a.group_by === 'account';
      return (
        `SELECT ${by ? 'ra.Name__c AS account, ' : ''}SUM(CASE WHEN op.IsWon__c = 'true' THEN 1 ELSE 0 END) AS won, COUNT(*) AS closed, ` +
        "ROUND(CAST(SUM(CASE WHEN op.IsWon__c = 'true' THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS NUMERIC(18, 6)), 2) AS win_rate_pct, " +
        "SUM(CASE WHEN op.IsWon__c = 'true' THEN op.Amount__c END) AS won_amount " +
        `FROM ${T.opportunity} op LEFT JOIN ${T.viewRcAccount} ra ON ra.Id__c = op.AccountId__c${where(w)}` +
        (by ? ' GROUP BY ra.Name__c ORDER BY closed DESC, account' : ' HAVING COUNT(*) > 0') + LIMIT
      );
    },
  },

  billed_vs_booked: {
    filters: ['account', 'date_from', 'date_to'],
    groups: ['account'],
    sellerScoped: true,
    definition: 'Booked = Total Amount on activated insertion orders (as booked_revenue). Billed = invoice amount, any status, on those orders\' invoices. billed_pct = billed / booked x 100. date_from/date_to filter on the order effective date.',
    sql(a, seller) {
      const w = ["o.IsDeleted__c = 'false'", "o.Status_c__c = 'Activated'"];
      if (seller) w.push(ownedBy('o.Account_c__c'));
      if (a.account) w.push(accountIs);
      if (a.date_from) w.push(`${date('o.Effective_Date_c__c')} >= ${date(':date_from')}`);
      if (a.date_to) w.push(`${date('o.Effective_Date_c__c')} <= ${date(':date_to')}`);
      const by = a.group_by === 'account';
      return (
        `WITH key_names AS (${KEY_NAMES}), inv AS (SELECT insertion_order_key__c AS k, SUM(amount__c) AS billed FROM ${T.invoice} GROUP BY insertion_order_key__c) ` +
        `SELECT ${by ? 'a.Name__c AS account, ' : ''}SUM(o.Total_Amount_c__c) AS booked, SUM(COALESCE(inv.billed, 0)) AS billed, ` +
        'ROUND(CAST(SUM(COALESCE(inv.billed, 0)) * 100.0 / NULLIF(SUM(o.Total_Amount_c__c), 0) AS NUMERIC(18, 6)), 2) AS billed_pct, COUNT(*) AS orders ' +
        `FROM ${T.order} o LEFT JOIN inv ON inv.k = o.View_Key_c__c LEFT JOIN ${T.account} a ON a.Id__c = o.Account_c__c${where(w)}` +
        (by ? ' GROUP BY a.Name__c ORDER BY booked DESC, account' : ' HAVING COUNT(*) > 0') + LIMIT
      );
    },
  },

  // Defined, but the view-rc streams they need are not active in Data 360 yet. They answer "not available", never zero.
  quote_to_order_conversion: {
    filters: [],
    groups: [],
    sellerScoped: false,
    unavailable: 'Not available yet: the view-rc Quote and Order data streams are not active in Data 360, so quotes cannot be matched to orders. This does not mean zero.',
    definition: 'Quotes that became an order / quotes x 100, for view-rc quotes in the period (planned).',
  },
  contract_value: {
    filters: [],
    groups: [],
    sellerScoped: false,
    unavailable: 'Not available yet: the view-rc Contract data stream is not active in Data 360. This does not mean zero.',
    definition: 'Sum of contract value on activated view-rc contracts (planned).',
  },
};

// Conditions shared by the opportunity metrics.
function oppFilters(a, seller) {
  const w = [];
  if (seller) w.push(ownedBy('op.AccountId__c'));
  if (a.account) w.push('LOWER(ra.Name__c) = LOWER(:account)');
  if (a.date_from) w.push(`${date('op.CloseDate__c')} >= ${date(':date_from')}`);
  if (a.date_to) w.push(`${date('op.CloseDate__c')} <= ${date(':date_to')}`);
  return w;
}

// ---------- input checks ----------
// & is allowed (real account names use it). Values only ever travel as bind parameters or typed JSON literals, never
// inside SQL or formula text, so no character here needs escaping.
const TEXT = /^[A-Za-z0-9 _.&-]{1,80}$/;
const isDate = (s) => {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return false;
  const d = new Date(s + 'T00:00:00Z');
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
};
/** Returns the checked arguments, or throws an Error with a message that is safe to show. */
export function checkArgs(raw) {
  const props = METRICS_TOOL.inputSchema.properties;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error('arguments must be an object');
  const unknown = Object.keys(raw).filter((k) => !Object.hasOwn(props, k));
  if (unknown.length) throw new Error('Unknown property. Allowed: ' + Object.keys(props).join(', '));
  if (!props.metric.enum.includes(raw.metric)) throw new Error('Unknown metric. Use one of: ' + props.metric.enum.join(', '));
  for (const k of ['account', 'flight', 'product'])
    if (raw[k] !== undefined && (typeof raw[k] !== 'string' || !TEXT.test(raw[k])))
      throw new Error(k + ' may only contain letters, numbers, spaces and _ . & - (80 characters at most).' + (k === 'account' ? ' For other names, use the account key.' : ''));
  for (const k of ['date_from', 'date_to', 'as_of'])
    if (raw[k] !== undefined && (typeof raw[k] !== 'string' || !isDate(raw[k]))) throw new Error(k + ' must be a valid date, YYYY-MM-DD');
  if (raw.behind_only !== undefined && typeof raw.behind_only !== 'boolean') throw new Error('behind_only must be true or false');
  if (raw.group_by !== undefined && !props.group_by.enum.includes(raw.group_by)) throw new Error('group_by must be one of: ' + props.group_by.enum.join(', '));
  if (raw.date_from && raw.date_to && raw.date_from > raw.date_to) throw new Error('date_from is after date_to');
  const m = METRICS[raw.metric];
  // Say so when a filter can't apply, rather than ignoring it and returning a wider number than was asked for.
  for (const k of Object.keys(raw)) if (k !== 'metric' && k !== 'group_by' && !m.filters.includes(k)) throw new Error(k + ' is not supported for ' + raw.metric + '. Supported: ' + m.filters.join(', '));
  if (raw.group_by && !m.groups.includes(raw.group_by)) throw new Error(raw.metric + ' can be grouped by: ' + m.groups.join(', '));
  return { ...raw };
}

// ---------- Data 360 Query API ----------
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
async function call(ctx, path, body) {
  for (let attempt = 0; ; attempt++) {
    const r = await fetch(ctx.domain + '/services/data/' + API_VERSION + '/ssot/query-sql' + path, {
      method: body ? 'POST' : 'GET',
      headers: { Authorization: 'Bearer ' + ctx.token, ...(body ? { 'Content-Type': 'application/json' } : {}) },
      ...(body ? { body: JSON.stringify(body) } : {}),
    });
    if (r.ok) return r.json();
    if (r.status === 429 && attempt === 0) {
      const s = Number(r.headers.get('retry-after') ?? 1);
      if (!(s > MAX_RETRY_WAIT_S)) {
        await wait((s >= 0 ? s : 1) * 1000);
        continue;
      }
    }
    // Status only: the response body can echo the SQL.
    if (r.status === 401 || r.status === 403) throw new Error('Data 360 refused the query (' + r.status + '). The connector\'s Salesforce user needs Data 360 query access');
    throw new Error('Data 360 query failed (' + r.status + ')');
  }
}
const DONE = new Set(['ResultsProduced', 'Finished']);
/** Runs one statement and returns its rows as objects: polls while it runs, then reads pages until `max` rows. */
export async function runSql(ctx, sql, params, max = ROW_CAP + 1) {
  const used = Object.entries(params).filter(([k]) => new RegExp(':' + k + '\\b').test(sql));
  const first = await call(ctx, '', { sql, sqlParameters: used.map(([name, value]) => ({ name, type: 'Varchar', value })) });
  let status = first.status || {};
  const id = encodeURIComponent(status.queryId || '');
  for (let i = 0; !DONE.has(status.completionStatus); i++) {
    if (i >= POLL_TRIES || !id) throw new Error('Data 360 did not finish the query in time. Try again or narrow the filters');
    await wait(POLL_MS);
    const s = await call(ctx, '/' + id);
    status = s.status || s;
  }
  let meta = first.metadata || [];
  const data = [...(first.data || [])];
  const total = Math.min(Number(status.rowCount ?? data.length), max);
  while (data.length < total) {
    const page = await call(ctx, '/' + id + '/rows?offset=' + data.length + '&rowLimit=' + (total - data.length));
    if (!page.data || !page.data.length) throw new Error('Data 360 returned an incomplete result');
    if (!meta.length) meta = page.metadata || [];
    data.push(...page.data);
  }
  return data.slice(0, max).map((row) => (Array.isArray(row) ? Object.fromEntries(meta.map((m, i) => [m.name, row[i]])) : row));
}

// ---------- the tool ----------
const ALL_ACCOUNTS = new Set(['finance', 'executive']);
/**
 * who: { email, team: { persona } }. ctx: { domain, getToken }.
 * Every persona other than finance and executive is limited to accounts the signed-in user owns.
 */
export async function askViewMetrics(raw, who, ctx) {
  const args = checkArgs(raw);
  const m = METRICS[args.metric];
  const persona = who.team.persona;
  const seller = !ALL_ACCOUNTS.has(persona);
  const today = new Date().toISOString().slice(0, 10);
  if (args.metric === 'pacing_pct' && !args.as_of) args.as_of = today;
  const { metric, ...filters } = args;
  let source = 'sql';
  let fallback;
  const result = (rows, scope, notes = []) => {
    const out = { metric, persona, scope, filters, rows: rows.slice(0, ROW_CAP), row_count: Math.min(rows.length, ROW_CAP), truncated: rows.length > ROW_CAP, definition: m.definition, notes };
    console.log(JSON.stringify({ tool: METRICS_TOOL.name, metric, persona, row_count: out.row_count, source, ...(fallback ? { fallback } : {}) }));
    return out;
  };

  if (m.unavailable) return result([], seller ? 'accounts owned by the signed-in user' : 'all accounts', [m.unavailable]);

  const sql = { domain: ctx.domain, token: await ctx.getToken() };
  const params = { ...filters, today };
  if (seller) {
    const users = who.email ? await runSql(sql, `SELECT Id__c AS id FROM ${T.viewRcUser} WHERE LOWER(Email__c) = LOWER(:email) LIMIT 2`, { email: who.email }) : [];
    // Two users with one email is ambiguous, so it gets no scope either.
    if (users.length !== 1 || !users[0].id) return result([], 'no account scope for this sign-in');
    params.owner_id = users[0].id;
    if (args.account) {
      const own = await runSql(sql, `SELECT Id__c AS id FROM ${T.viewRcAccount} WHERE OwnerId__c = :owner_id AND LOWER(Name__c) = LOWER(:account) LIMIT 1`, params);
      if (!own.length) throw new Error('not allowed for this sign-in');
    }
    if (!m.sellerScoped)
      return result([], 'accounts owned by the signed-in user', ['Not available for this persona: ' + metric + ' data has no link to account ownership, so it cannot be limited to your accounts. This does not mean zero.']);
  }
  let rows;
  if (!seller && process.env.VIEW_METRICS_SEMANTIC !== 'off') {
    try {
      const run = ctx.semanticRunner || gatewayRunner({ domain: sql.domain, token: sql.token, apiVersion: API_VERSION });
      rows = (await semanticRows(metric, args, run)).slice(0, ROW_CAP + 1);
      source = 'semantic';
    } catch {
      // Logged as a fixed code only: the error text can carry request details.
      fallback = 'semantic_error';
    }
  }
  if (!rows) rows = await runSql(sql, m.sql(args, seller), params);
  const notes = m.notes ? m.notes(rows) : [];
  if (!rows.length && seller) notes.push('No rows could be tied to accounts you own. Orders and flights may not yet be linked to your accounts in Data 360, so this does not mean zero.');
  else if (!rows.length && args.account) notes.push('Nothing matched. Check the exact account name: not every account key can be traced to a name, so this does not prove the value is zero.');
  return result(rows, seller ? 'accounts owned by the signed-in user' : 'all accounts', notes);
}
