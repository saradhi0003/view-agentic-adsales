// Semantic path for ask_view_metrics: the five metrics read through the Data 360 semantic model View_Ad_Sales_Semantic
// (Semantic Query API, POST /services/data/v64.0/semantic-engine/gateway) instead of fixed SQL.
// The metric definitions live in the model (data360/semantic/additions.json). This file only picks fields, filters and
// groups, then shapes the answer into exactly the rows the fixed SQL in metrics.js returns, so callers can't tell the
// paths apart. Any error here makes metrics.js fall back to the fixed SQL.
// Filter values are never spliced into an expression string: they travel as typed literals in the structured query.

export const SEMANTIC_MODEL = 'View_Ad_Sales_Semantic';
const MAX_GROUPS = 1000; // groups fetched before sorting; more than this and we let the SQL path answer

// ---------- query building blocks ----------
const tf = (tableName, name) => ({ tableField: { tableName, name } });
const sf = (name) => ({ semanticField: { name } });
const group = (expression, alias) => ({ expression, alias, rowGrouping: true });
const sum = (expression, alias) => ({ expression, alias, semanticAggregationMethod: 'SEMANTIC_AGGREGATION_METHOD_SUM' });
const calc = (name, alias) => ({ expression: sf(name), alias, semanticAggregationMethod: 'SEMANTIC_AGGREGATION_METHOD_USER_AGG' });
const ymd = (s) => {
  const [year, month, day] = s.split('-').map(Number);
  return { dateExpression: { year, month, day } };
};
const pred = (left, op, right) => ({ binaryPredicate: { leftExpression: left, binaryOperator: 'BINARY_OPERATOR_' + op, rightExpression: right } });
const text = (left, value, ignoreCase = true) => pred(left, ignoreCase ? 'EQUALS_IGNORE_CASE' : 'EQUALS', { stringExpression: value });
const join = (op, preds) =>
  preds.reduce((acc, p) => (acc ? { logicalBinaryPredicate: { logicalBinaryOperator: 'LOGICAL_BINARY_OPERATOR_' + op, leftPredicate: acc, rightPredicate: p } } : p), null);
const all = (preds) => join('AND', preds.filter(Boolean));
const any = (preds) => join('OR', preds);

const F = {
  order: 'Insertion_Order_c_devsaradhi',
  flight: 'Flight_c_devsaradhi',
  delivery: 'AdServer_Delivery_Daily',
  account: 'Account',
  invoice: 'Invoice',
  avails: 'Avail_Forecast',
  placement: 'Placement',
  billTo: 'Bill_To_Account',
  opp: 'Opportunity_ViewRC',
  rcAccount: 'RC_Account',
};
const accountName = tf(F.account, 'Account_Name');

// ---------- shaping helpers (match the SQL's types and rounding) ----------
const num = (v) => (v === null || v === undefined || v === '' ? null : Number(v));
const round = (v, places) => {
  if (v === null) return null;
  const f = 10 ** places;
  const six = Math.round(v * 1e6) / 1e6; // the SQL casts to NUMERIC(18, 6) before rounding
  return Math.sign(six) * Math.round(Math.abs(six) * f) / f;
};
const day = (v) => {
  if (v === null || v === undefined || v === '') return null;
  if (typeof v === 'number') return new Date(v).toISOString().slice(0, 10);
  return String(v).slice(0, 10);
};
const fromEpochDay = (n) => (n === null ? null : new Date(n * 86400000).toISOString().slice(0, 10));
const cmp = (a, b, desc = false) => {
  // PostgreSQL-style: NULLS LAST for ASC, NULLS FIRST for DESC.
  if (a === b) return 0;
  if (a === null || a === undefined) return desc ? -1 : 1;
  if (b === null || b === undefined) return desc ? 1 : -1;
  const r = a < b ? -1 : 1;
  return desc ? -r : r;
};
const by = (...keys) => (x, y) => {
  for (const [k, desc] of keys) {
    const r = cmp(x[k], y[k], desc);
    if (r) return r;
  }
  return 0;
};

// Account key -> name, traced only through IDs (invoice -> its order -> the order's bill-to account), and only when a
// key leads to exactly one name. Same rule as KEY_NAMES in metrics.js.
async function keyNames(run) {
  const rows = await run({
    fields: [group(tf(F.invoice, 'Inv_Bill_To_Account_Key'), 'k'), group(tf(F.billTo, 'BillTo_Account_Name'), 'nm'), calc('Invoice_Rows_clc', 'n')],
  });
  const seen = new Map();
  for (const r of rows) {
    if (r.k === null || r.nm === null || r.nm === undefined) continue;
    if (!seen.has(r.k)) seen.set(r.k, new Set());
    seen.get(r.k).add(r.nm);
  }
  return new Map([...seen].filter(([, s]) => s.size === 1).map(([k, s]) => [k, [...s][0]]));
}
const lower = (s) => String(s).toLowerCase();

// Account filter for order/flight metrics: the name itself (any case), or the one name traced from an account key.
async function accountFilter(args, run) {
  if (!args.account) return null;
  const names = await keyNames(run);
  const traced = [...names].filter(([k]) => lower(k) === lower(args.account)).map(([, nm]) => nm);
  return any([text(accountName, args.account), ...traced.map((nm) => text(accountName, nm, false))]);
}

function flightFilters(args) {
  const w = [text(tf(F.flight, 'Deleted_3'), 'false', false)];
  if (args.flight) w.push(text(tf(F.flight, 'View_Key_2'), args.flight));
  if (args.product) w.push(any([text(tf(F.flight, 'Product_Code_2'), args.product), text(tf(F.flight, 'Product_Code_2'), 'ADS_' + args.product + '_Impressions')]));
  return w;
}

// ---------- the metrics ----------
const BUILD = {
  async booked_revenue(args, run) {
    const by_ = args.group_by === 'account';
    const rows = await run({
      fields: [...(by_ ? [group(accountName, 'account')] : []), calc('Booked_Revenue_clc', 'booked_revenue'), calc('Booked_Orders_clc', 'orders')],
      filter: all([
        text(tf(F.order, 'Status'), 'Activated', false),
        text(tf(F.order, 'Deleted_4'), 'false', false),
        await accountFilter(args, run),
        args.date_from && pred(tf(F.order, 'Effective_Date'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
        args.date_to && pred(tf(F.order, 'Effective_Date'), 'LESS_OR_EQUAL', ymd(args.date_to)),
      ]),
    });
    const out = rows
      .map((r) => ({ ...(by_ ? { account: r.account ?? null } : {}), booked_revenue: num(r.booked_revenue), orders: num(r.orders) ?? 0 }))
      .filter((r) => r.orders > 0);
    return by_ ? out.sort(by(['booked_revenue', true], ['account'])) : out;
  },

  async pacing_pct(args, run) {
    const rows = await run({
      fields: [
        group(tf(F.flight, 'View_Key_2'), 'flight'),
        group(accountName, 'account'),
        group(tf(F.flight, 'Product_Code_2'), 'product'),
        group(tf(F.flight, 'Start_Date'), 'start_date'),
        group(tf(F.flight, 'End_Date'), 'end_date'),
        sum(tf(F.flight, 'Goal_Impressions'), 'goal'),
        calc('Delivered_To_As_Of_clc', 'delivered'),
        calc('Expected_Imps_clc', 'expected'),
        calc('Pacing_Pct_clc', 'pacing_pct'),
        calc('Delivery_Through_Epoch_Day_clc', 'through'),
      ],
      parameters: [{ name: 'As_Of_Date', value: args.as_of }],
      filter: all([
        ...flightFilters(args),
        await accountFilter(args, run),
        args.date_from && pred(tf(F.flight, 'End_Date'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
        args.date_to && pred(tf(F.flight, 'Start_Date'), 'LESS_OR_EQUAL', ymd(args.date_to)),
      ]),
    });
    const out = rows.map((r) => {
      const start = day(r.start_date);
      const end = day(r.end_date);
      const expected = num(r.expected);
      const pct = num(r.pacing_pct);
      const through = fromEpochDay(num(r.through));
      const label = expected === null || expected <= 0 ? 'not_started' : pct < 90 ? 'behind' : pct > 110 ? 'ahead' : 'on_track';
      const until = end !== null && end < args.as_of ? end : args.as_of;
      return {
        flight: r.flight ?? null,
        account: r.account ?? null,
        product: r.product ?? null,
        start_date: start,
        end_date: end,
        goal: num(r.goal),
        delivered: num(r.delivered) ?? 0,
        expected: expected === null ? null : Math.round(expected),
        pacing_pct: expected !== null && expected > 0 ? round(pct, 2) : null,
        label,
        delivery_through: through,
        delivery_incomplete: start === null ? null : args.as_of >= start && (through === null || through < until),
      };
    });
    return out.filter((r) => !args.behind_only || r.label === 'behind').sort(by(['pacing_pct'], ['flight']));
  },

  async overdue_ar(args, run) {
    let keys = null;
    let names = null;
    if (args.account || args.group_by === 'account') names = await keyNames(run);
    if (args.account) {
      const all_ = await run({ fields: [group(tf(F.invoice, 'Inv_Bill_To_Account_Key'), 'k'), calc('Invoice_Rows_clc', 'n')] });
      keys = all_.map((r) => r.k).filter((k) => k !== null && (lower(k) === lower(args.account) || (names.has(k) && lower(names.get(k)) === lower(args.account))));
      if (!keys.length) return [];
    }
    const filter = all([
      pred(sf('Is_Overdue_clc'), 'EQUALS', { boolExpression: true }),
      keys && any(keys.map((k) => text(tf(F.invoice, 'Inv_Bill_To_Account_Key'), k, false))),
      args.date_from && pred(tf(F.invoice, 'Inv_Due_Date'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
      args.date_to && pred(tf(F.invoice, 'Inv_Due_Date'), 'LESS_OR_EQUAL', ymd(args.date_to)),
    ]);
    if (args.group_by === 'account') {
      const rows = await run({
        fields: [
          group(tf(F.invoice, 'Inv_Bill_To_Account_Key'), 'account_key'),
          calc('Overdue_AR_clc', 'overdue_amount'),
          calc('Overdue_1_30_clc', 'b1'),
          calc('Overdue_31_60_clc', 'b2'),
          calc('Overdue_61_90_clc', 'b3'),
          calc('Overdue_90_plus_clc', 'b4'),
          calc('Overdue_Invoices_clc', 'invoices'),
          calc('Oldest_Days_Overdue_clc', 'oldest'),
        ],
        filter,
      });
      return rows
        .map((r) => ({
          account_key: r.account_key ?? null,
          account: (r.account_key !== null && names.get(r.account_key)) || null,
          overdue_amount: num(r.overdue_amount),
          '1-30': num(r.b1),
          '31-60': num(r.b2),
          '61-90': num(r.b3),
          '90+': num(r.b4),
          invoices: num(r.invoices),
          oldest_days_overdue: num(r.oldest),
        }))
        .sort(by(['overdue_amount', true], ['account_key']));
    }
    const ORDER = ['1-30', '31-60', '61-90', '90+'];
    const rows = await run({ fields: [group(sf('Aging_Bucket_clc'), 'aging_bucket'), calc('Overdue_AR_clc', 'overdue_amount'), calc('Overdue_Invoices_clc', 'invoices')], filter });
    return rows
      .filter((r) => ORDER.includes(r.aging_bucket))
      .map((r) => ({ aging_bucket: r.aging_bucket, overdue_amount: num(r.overdue_amount), invoices: num(r.invoices) }))
      .sort((a, b) => ORDER.indexOf(a.aging_bucket) - ORDER.indexOf(b.aging_bucket));
  },

  async sell_through(args, run) {
    const by_ = args.group_by === 'product';
    const rows = await run({
      fields: [
        ...(by_ ? [group(tf(F.placement, 'Plc_Surface'), 'product')] : []),
        sum(tf(F.avails, 'Avail_Booked'), 'booked'),
        sum(tf(F.avails, 'Avail_Held'), 'held'),
        sum(tf(F.avails, 'Avail_Forecast_Imps'), 'forecast_impressions'),
        calc('Sell_Through_Pct_clc', 'sell_through_pct'),
        { expression: tf(F.avails, 'Avail_Date'), alias: 'first_date', semanticAggregationMethod: 'SEMANTIC_AGGREGATION_METHOD_MIN' },
        { expression: tf(F.avails, 'Avail_Date'), alias: 'last_date', semanticAggregationMethod: 'SEMANTIC_AGGREGATION_METHOD_MAX' },
        calc('Avail_Rows_clc', 'n'),
      ],
      filter: all([
        args.product && text(tf(F.placement, 'Plc_Surface'), args.product),
        args.date_from && pred(tf(F.avails, 'Avail_Date'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
        args.date_to && pred(tf(F.avails, 'Avail_Date'), 'LESS_OR_EQUAL', ymd(args.date_to)),
      ]),
    });
    const out = rows
      .filter((r) => num(r.n) > 0)
      .map((r) => ({
        ...(by_ ? { product: r.product ?? null } : {}),
        booked: num(r.booked),
        held: num(r.held),
        forecast_impressions: num(r.forecast_impressions),
        sell_through_pct: round(num(r.sell_through_pct), 2),
        first_date: day(r.first_date),
        last_date: day(r.last_date),
      }));
    return by_ ? out.sort(by(['product'])) : out;
  },

  async effective_cpm(args, run) {
    const col = { account: accountName, flight: tf(F.flight, 'View_Key_2'), product: tf(F.flight, 'Product_Code_2') }[args.group_by];
    const rows = await run({
      fields: [
        ...(col ? [group(col, args.group_by)] : []),
        sum(tf(F.delivery, 'spend'), 'delivered_spend'),
        sum(tf(F.delivery, 'impressions'), 'delivered_impressions'),
        calc('Effective_CPM_clc', 'effective_cpm'),
        calc('Delivery_Rows_clc', 'n'),
      ],
      filter: all([
        ...flightFilters(args),
        await accountFilter(args, run),
        args.date_from && pred(sf('Delivery_Day_clc'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
        args.date_to && pred(sf('Delivery_Day_clc'), 'LESS_OR_EQUAL', ymd(args.date_to)),
      ]),
    });
    const out = rows
      .filter((r) => num(r.n) > 0)
      .map((r) => ({
        ...(col ? { [args.group_by]: r[args.group_by] ?? null } : {}),
        delivered_spend: num(r.delivered_spend),
        delivered_impressions: num(r.delivered_impressions),
        effective_cpm: round(num(r.effective_cpm), 2),
      }));
    return col ? out.sort(by([args.group_by])) : out;
  },

  async pipeline(args, run) {
    const col = { stage: tf(F.opp, 'Opp_Stage'), account: tf(F.rcAccount, 'RC_Account_Name') }[args.group_by];
    const rows = await run({
      fields: [...(col ? [group(col, args.group_by)] : []), calc('Pipeline_Amount_clc', 'pipeline_amount'), calc('Open_Opps_clc', 'open_opportunities')],
      filter: all([text(tf(F.opp, 'Opp_Is_Closed'), 'false', false), text(tf(F.opp, 'Opp_Is_Deleted'), 'false', false), ...oppFilters(args)]),
    });
    const out = rows
      .map((r) => ({ ...(col ? { [args.group_by]: r[args.group_by] ?? null } : {}), pipeline_amount: num(r.pipeline_amount), open_opportunities: num(r.open_opportunities) ?? 0 }))
      .filter((r) => r.open_opportunities > 0);
    return col ? out.sort(by(['pipeline_amount', true], [args.group_by])) : out;
  },

  async win_rate(args, run) {
    const by_ = args.group_by === 'account';
    const rows = await run({
      fields: [
        ...(by_ ? [group(tf(F.rcAccount, 'RC_Account_Name'), 'account')] : []),
        calc('Won_Opps_clc', 'won'),
        calc('Closed_Opps_clc', 'closed'),
        calc('Win_Rate_Pct_clc', 'win_rate_pct'),
        calc('Won_Amount_clc', 'won_amount'),
      ],
      filter: all([text(tf(F.opp, 'Opp_Is_Closed'), 'true', false), text(tf(F.opp, 'Opp_Is_Deleted'), 'false', false), ...oppFilters(args)]),
    });
    const out = rows
      .map((r) => ({ ...(by_ ? { account: r.account ?? null } : {}), won: num(r.won) ?? 0, closed: num(r.closed) ?? 0, win_rate_pct: round(num(r.win_rate_pct), 2), won_amount: num(r.won_amount) }))
      .filter((r) => r.closed > 0);
    return by_ ? out.sort(by(['closed', true], ['account'])) : out;
  },

  async billed_vs_booked(args, run) {
    const by_ = args.group_by === 'account';
    const rows = await run({
      fields: [
        ...(by_ ? [group(accountName, 'account')] : []),
        calc('Booked_Revenue_clc', 'booked'),
        calc('Billed_Amount_clc', 'billed'),
        calc('Billed_Pct_clc', 'billed_pct'),
        calc('Booked_Orders_clc', 'orders'),
      ],
      filter: all([
        text(tf(F.order, 'Status'), 'Activated', false),
        text(tf(F.order, 'Deleted_4'), 'false', false),
        await accountFilter(args, run),
        args.date_from && pred(tf(F.order, 'Effective_Date'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
        args.date_to && pred(tf(F.order, 'Effective_Date'), 'LESS_OR_EQUAL', ymd(args.date_to)),
      ]),
    });
    const out = rows
      .map((r) => ({ ...(by_ ? { account: r.account ?? null } : {}), booked: num(r.booked), billed: num(r.billed) ?? 0, billed_pct: round(num(r.billed_pct) ?? (num(r.booked) ? 0 : null), 2), orders: num(r.orders) ?? 0 }))
      .filter((r) => r.orders > 0);
    return by_ ? out.sort(by(['booked', true], ['account'])) : out;
  },
};

// Filters shared by the opportunity metrics (view-rc account name, close date).
function oppFilters(args) {
  return [
    args.account && text(tf(F.rcAccount, 'RC_Account_Name'), args.account),
    args.date_from && pred(sf('Opp_Close_Day_clc'), 'GREATER_OR_EQUAL', ymd(args.date_from)),
    args.date_to && pred(sf('Opp_Close_Day_clc'), 'LESS_OR_EQUAL', ymd(args.date_to)),
  ];
}

/**
 * Rows for one metric through the semantic model, shaped and ordered like the fixed SQL. `run(structuredSemanticQuery)`
 * returns the rows of one semantic query as objects keyed by alias. Throws on anything unexpected.
 */
export async function semanticRows(metric, args, run) {
  const build = BUILD[metric];
  if (!build) throw new Error('no semantic definition for ' + metric);
  const guarded = async (q) => {
    const rows = await run({
      ...q,
      semanticContext: { timezone: { id: 'UTC' } }, // "today" for overdue AR is the UTC date, like the SQL path
      options: { limitOptions: { limit: MAX_GROUPS } },
    });
    if (!Array.isArray(rows)) throw new Error('semantic query returned no rows array');
    if (rows.length >= MAX_GROUPS) throw new Error('semantic result too large');
    return rows;
  };
  return build(args, guarded);
}

// ---------- Semantic Query API ----------
const GATEWAY = '/semantic-engine/gateway';
// The gateway HTML-escapes text values ("Harbor &amp; Pine Agency"); the stored value, and the SQL path, have a plain "&".
const ENTITIES = { '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'", '&#x27;': "'", '&amp;': '&' };
const unescape = (v) => (typeof v === 'string' ? v.replace(/&(lt|gt|quot|#39|#x27|amp);/g, (m) => ENTITIES[m]) : v);
/** Parses a gateway response into objects keyed by alias, in the column order the response gives. */
export function gatewayRows(body) {
  const qr = body && body.queryResults;
  if (!qr || !qr.queryMetadata || !qr.queryMetadata.fields) throw new Error('semantic query returned an unexpected response');
  const cols = Object.entries(qr.queryMetadata.fields)
    .sort((a, b) => a[1].placeInOrder - b[1].placeInOrder)
    .map(([k]) => k);
  return ((qr.queryData && qr.queryData.rows) || []).map((r) => Object.fromEntries(cols.map((k, i) => [k, unescape(r.values[i] ?? null)])));
}

/** Returns run(query) for the saved model, over HTTP. ctx: { domain, token, apiVersion }. */
export function gatewayRunner(ctx, model = SEMANTIC_MODEL) {
  return async (structuredSemanticQuery) => {
    for (let attempt = 0; ; attempt++) {
      const r = await fetch(ctx.domain + '/services/data/' + ctx.apiVersion + GATEWAY, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + ctx.token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ semanticModelApiName: model, structuredSemanticQuery }),
      });
      if (r.ok) return gatewayRows(await r.json());
      if (r.status === 429 && attempt === 0) {
        const s = Number(r.headers.get('retry-after') ?? 1);
        if (s >= 0 && s <= 5) {
          await new Promise((res) => setTimeout(res, s * 1000));
          continue;
        }
      }
      // Status only, never the body.
      throw new Error('semantic query failed (' + r.status + ')');
    }
  };
}
