-- Demo external-systems schema for View ad sales (Postman + Salesforce Named Credentials).
-- Production would use the Supabase service role from a secure backend, not permissive anon write policies.

-- Ad server trafficking
CREATE TABLE public.adserver_line_items (
  ad_server_line_item_id text PRIMARY KEY,
  ad_server_order_id text NOT NULL,
  flight_id text NOT NULL,
  order_id text NOT NULL,
  product_code text NOT NULL,
  name text,
  status text NOT NULL DEFAULT 'READY',
  cost_per_unit_micro bigint,
  currency_code text DEFAULT 'USD',
  start_date timestamptz,
  end_date timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.adserver_delivery_daily (
  delivery_id text PRIMARY KEY,
  flight_id text NOT NULL,
  ad_server_line_item_id text NOT NULL REFERENCES public.adserver_line_items (ad_server_line_item_id),
  order_id text NOT NULL,
  product_code text NOT NULL,
  delivery_date timestamptz NOT NULL,
  impressions bigint NOT NULL DEFAULT 0,
  clicks bigint NOT NULL DEFAULT 0,
  completed_views bigint NOT NULL DEFAULT 0,
  viewable_impressions bigint NOT NULL DEFAULT 0,
  spend numeric(14, 2) NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX adserver_delivery_daily_order_date_idx
  ON public.adserver_delivery_daily (order_id, delivery_date);

-- Programmatic (SSP / DSP views of the same deal IDs as data/csv/programmatic_deals.csv)
CREATE TABLE public.ssp_deals (
  deal_id text PRIMARY KEY,
  deal_type text NOT NULL,
  ssp_partner_key text,
  floor_cpm numeric(10, 2),
  fixed_cpm numeric(10, 2),
  goal_impressions bigint,
  start_date date,
  end_date date,
  status text NOT NULL DEFAULT 'Active',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.dsp_deals (
  deal_id text PRIMARY KEY,
  deal_type text NOT NULL,
  dsp_partner_key text,
  buyer_account_key text,
  floor_cpm numeric(10, 2),
  accepted boolean NOT NULL DEFAULT false,
  accepted_at timestamptz,
  status text NOT NULL DEFAULT 'Active',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ERP / billing (net 30)
CREATE TABLE public.erp_invoices (
  invoice_key text PRIMARY KEY,
  order_id text NOT NULL,
  erp_invoice_id text NOT NULL UNIQUE,
  bill_to_account_key text,
  invoice_date date NOT NULL,
  due_date date NOT NULL,
  amount numeric(14, 2) NOT NULL,
  amount_paid numeric(14, 2) NOT NULL DEFAULT 0,
  billing_basis text,
  status text NOT NULL DEFAULT 'Open',
  payment_terms text NOT NULL DEFAULT 'Net 30',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Measurement (lift, reach, attribution per flight / campaign)
CREATE TABLE public.measurement_results (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  flight_id text NOT NULL,
  order_id text NOT NULL,
  metric_type text NOT NULL CHECK (metric_type IN ('lift', 'attribution', 'reach')),
  ad_server_order_id text,
  payload jsonb NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX measurement_results_flight_metric_idx
  ON public.measurement_results (flight_id, metric_type);

-- Inbound RFPs from an outside buyer agent
CREATE TABLE public.buyer_agent_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  proposal_id text NOT NULL,
  buyer_name text NOT NULL,
  product_code text NOT NULL,
  impressions bigint,
  proposed_cpm numeric(10, 2),
  currency_code text DEFAULT 'USD',
  round integer NOT NULL DEFAULT 1,
  flight_start date,
  flight_end date,
  status text NOT NULL DEFAULT 'pending',
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX buyer_agent_requests_proposal_round_idx
  ON public.buyer_agent_requests (proposal_id, round);

-- Grants for PostgREST roles
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO anon, authenticated;
GRANT INSERT, UPDATE ON public.adserver_delivery_daily TO anon, authenticated;
GRANT INSERT, UPDATE ON public.erp_invoices TO anon, authenticated;
GRANT INSERT, UPDATE ON public.measurement_results TO anon, authenticated;
GRANT INSERT, UPDATE ON public.buyer_agent_requests TO anon, authenticated;

ALTER TABLE public.adserver_line_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.adserver_delivery_daily ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ssp_deals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dsp_deals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.erp_invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.measurement_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.buyer_agent_requests ENABLE ROW LEVEL SECURITY;

-- Demo policies: world-readable; writes only where Postman "feeds" data
CREATE POLICY "demo_anon_select_adserver_line_items"
  ON public.adserver_line_items FOR SELECT TO anon USING (true);

CREATE POLICY "demo_anon_select_adserver_delivery_daily"
  ON public.adserver_delivery_daily FOR SELECT TO anon USING (true);
CREATE POLICY "demo_anon_insert_adserver_delivery_daily"
  ON public.adserver_delivery_daily FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "demo_anon_update_adserver_delivery_daily"
  ON public.adserver_delivery_daily FOR UPDATE TO anon USING (true) WITH CHECK (true);

CREATE POLICY "demo_anon_select_ssp_deals"
  ON public.ssp_deals FOR SELECT TO anon USING (true);

CREATE POLICY "demo_anon_select_dsp_deals"
  ON public.dsp_deals FOR SELECT TO anon USING (true);

CREATE POLICY "demo_anon_select_erp_invoices"
  ON public.erp_invoices FOR SELECT TO anon USING (true);
CREATE POLICY "demo_anon_insert_erp_invoices"
  ON public.erp_invoices FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "demo_anon_update_erp_invoices"
  ON public.erp_invoices FOR UPDATE TO anon USING (true) WITH CHECK (true);

CREATE POLICY "demo_anon_select_measurement_results"
  ON public.measurement_results FOR SELECT TO anon USING (true);
CREATE POLICY "demo_anon_insert_measurement_results"
  ON public.measurement_results FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "demo_anon_update_measurement_results"
  ON public.measurement_results FOR UPDATE TO anon USING (true) WITH CHECK (true);

CREATE POLICY "demo_anon_select_buyer_agent_requests"
  ON public.buyer_agent_requests FOR SELECT TO anon USING (true);
CREATE POLICY "demo_anon_insert_buyer_agent_requests"
  ON public.buyer_agent_requests FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "demo_anon_update_buyer_agent_requests"
  ON public.buyer_agent_requests FOR UPDATE TO anon USING (true) WITH CHECK (true);