-- P0 engine tables that do not fit in view-rc (5 MB Developer Edition limit), plus the 13 Data 360 feeds.
-- Lives only in the Supabase View demo project. Data 360 reads it through the PostgreSQL connector.
-- Server-only: RLS is on for every table and there are no policies, so anon/authenticated get nothing.
-- last_modified supports incremental Data 360 pulls.

create schema if not exists view_engine;
revoke all on schema view_engine from public, anon, authenticated;

-- ---------- Revenue Cloud objects that did not fit ----------
create table if not exists view_engine.commitment (
  record_id text primary key,              -- = view_key
  view_key text not null unique,
  account_key text,                        -- Account.View_Key__c in view-rc
  insertion_order_key text,                -- Insertion_Order__c.View_Key__c in view-rc
  commit_amount numeric(14,2),
  period text,
  attainment_pct numeric(6,2),
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.creative (
  record_id text primary key,
  view_key text not null unique,
  flight_key text,                         -- Flight__c.View_Key__c in view-rc
  language text,
  length_sec integer,
  spec_status text,
  approval_status text,
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.political_record (
  record_id text primary key,
  view_key text not null unique,
  insertion_order_key text,
  sponsor_type text,
  "window" text,
  disclosure text,
  rate_check text,
  status text,
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.credit_memo (
  record_id text primary key,
  view_key text not null unique,
  invoice_key text,                        -- view_engine.invoice.view_key
  reason text,
  amount numeric(14,2),
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.makegood (
  record_id text primary key,
  view_key text not null unique,
  flight_key text,
  shortfall_imps bigint,
  remedy text,
  status text,
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.revshare_terms (
  record_id text primary key,
  view_key text not null unique,
  partner_key text,                        -- Account.View_Key__c (rev-share partner) in view-rc
  share_pct numeric(6,2),
  basis text,
  settle_day integer,
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.revshare_settlement (
  record_id text primary key,
  view_key text not null unique,
  partner_key text,
  month text,
  revenue numeric(14,2),
  payable numeric(14,2),
  status text,
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.quota (
  record_id text primary key,
  view_key text not null unique,
  kind text,
  rep_key text,
  rep_name text,
  quarter text,
  quota numeric(14,2),
  territory text,
  last_modified timestamptz not null default now()
);

-- All invoices and payments (moved out of view-rc).
create table if not exists view_engine.invoice (
  record_id text primary key,
  view_key text not null unique,
  insertion_order_key text,
  bill_to_account_key text,
  erp_invoice_id text,
  invoice_date date,
  due_date date,
  amount numeric(14,2),
  gross numeric(14,2),
  commission numeric(14,2),
  net_due numeric(14,2),
  disputed boolean,
  billing_basis text,
  status text,
  rev_rec_method text,
  last_modified timestamptz not null default now()
);

create table if not exists view_engine.payment (
  record_id text primary key,
  view_key text not null unique,
  invoice_key text,
  payment_date date,
  amount numeric(14,2),
  method text,
  days_late integer,
  last_modified timestamptz not null default now()
);

-- ---------- The 13 Data 360 feeds (record_id as built by scripts/data360/ingest.py) ----------
create table if not exists view_engine.view_placement (
  record_id text primary key, placement_id text, surface text, format text, language text,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_avail_forecast (
  record_id text primary key, placement_id text, daypart text, date date,
  forecast_imps bigint, booked bigint, held bigint,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_segment (
  record_id text primary key, segment_id text, definition text, consent_basis text,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_segment_size (
  record_id text primary key, segment_id text, date date, size bigint,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_delivery_log (
  record_id text primary key, line_key text, date date, expected bigint, delivered bigint,
  completion numeric(8,4), avg_frequency numeric(8,4),
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_measurement (
  record_id text primary key, line_key text, week date, vendor text,
  first_party_imps bigint, third_party_imps bigint, gap_pct numeric(8,4), viewability numeric(8,4),
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_conversion (
  record_id text primary key, campaign_key text, date date, conversion_type text,
  count bigint, attributed_revenue numeric(14,2),
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_consent_rule (
  record_id text primary key, rule_id text, regime text, category text, allowed text,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_brand_safety_rule (
  record_id text primary key, rule_id text, category text, tier integer, action text,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_event (
  record_id text primary key, event_id text, date date, name text, type text, expected_lift numeric(8,4),
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_decision_log (
  record_id text primary key, decision_id text, agent text, topic text, decision_type text,
  context text, action text, outcome text, outcome_value numeric(14,4), playbook_version text,
  backend text, shadow text, ts timestamptz,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_playbook_stat (
  record_id text primary key, agent text, segment text, rule text, lift numeric(8,4), samples integer,
  last_modified timestamptz not null default now());
create table if not exists view_engine.view_forecast_snapshot (
  record_id text primary key, week date, rep_key text, "commit" numeric(14,2), best_case numeric(14,2), actual numeric(14,2),
  last_modified timestamptz not null default now());

do $$
declare t text;
begin
  foreach t in array array['commitment','creative','political_record','credit_memo','makegood','revshare_terms',
    'revshare_settlement','quota','invoice','payment','view_placement','view_avail_forecast','view_segment',
    'view_segment_size','view_delivery_log','view_measurement','view_conversion','view_consent_rule',
    'view_brand_safety_rule','view_event','view_decision_log','view_playbook_stat','view_forecast_snapshot']
  loop
    execute format('alter table view_engine.%I enable row level security', t);
    execute format('revoke all on view_engine.%I from public, anon, authenticated', t);
    execute format('create index if not exists %I on view_engine.%I (last_modified)', t || '_last_modified_idx', t);
  end loop;
end $$;
