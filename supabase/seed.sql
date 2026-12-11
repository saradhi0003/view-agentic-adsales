-- Small demo seed (full delivery history loaded via scripts/supabase/load_delivery.py)

INSERT INTO public.adserver_line_items (
  ad_server_line_item_id, ad_server_order_id, flight_id, order_id, product_code,
  name, status, cost_per_unit_micro, start_date, end_date
) VALUES (
  'LI-80000', 'ADSRV-70010', 'FL0001', 'IO010', 'ADS_CTV_Impressions',
  'CTV guaranteed run', 'READY', 35700000,
  '2026-02-01T00:00:00Z', '2026-05-02T23:59:59Z'
);

INSERT INTO public.adserver_delivery_daily (
  delivery_id, flight_id, ad_server_line_item_id, order_id, product_code,
  delivery_date, impressions, clicks, completed_views, viewable_impressions, spend
) VALUES
  (
    'FL0001-2026-02-01', 'FL0001', 'LI-80000', 'IO010', 'ADS_CTV_Impressions',
    '2026-02-01T00:00:00Z', 96383, 210, 65476, 55988, 3440.87
  ),
  (
    'FL0001-2026-02-02', 'FL0001', 'LI-80000', 'IO010', 'ADS_CTV_Impressions',
    '2026-02-02T00:00:00Z', 105557, 342, 71636, 68111, 3768.38
  );

INSERT INTO public.ssp_deals (
  deal_id, deal_type, ssp_partner_key, floor_cpm, fixed_cpm, goal_impressions,
  start_date, end_date, status
) VALUES
  ('VIEW-PR-1001', 'Programmatic Guaranteed', 'A029', NULL, 26, 1000000, '2026-10-01', '2026-12-31', 'Active'),
  ('VIEW-PM-1005', 'PMP', 'A029', 18, NULL, NULL, '2026-10-01', '2026-12-31', 'Active');

INSERT INTO public.dsp_deals (
  deal_id, deal_type, dsp_partner_key, buyer_account_key, floor_cpm, accepted, status
) VALUES
  ('VIEW-PR-1001', 'Programmatic Guaranteed', 'A030', 'A017', NULL, true, 'Active'),
  ('VIEW-PM-1005', 'PMP', 'A030', 'A026', 18, false, 'Active');

INSERT INTO public.erp_invoices (
  invoice_key, order_id, erp_invoice_id, bill_to_account_key,
  invoice_date, due_date, amount, amount_paid, billing_basis, status, payment_terms
) VALUES
  (
    'INV0001', 'IO010', 'ERP-INV-20002', 'A022',
    '2026-02-28', '2026-04-29', 112316.15, 112316.15,
    'Delivered (broadcast month)', 'Paid', 'Net 30'
  ),
  (
    'INV0004', 'IO010', 'ERP-INV-20005', 'A022',
    '2026-05-28', '2026-07-27', 9226.51, 0,
    'Delivered (broadcast month)', 'Overdue', 'Net 30'
  );

INSERT INTO public.measurement_results (flight_id, order_id, metric_type, ad_server_order_id, payload)
VALUES
  (
    'FL0001', 'IO010', 'lift', 'ADSRV-70010',
    '{"liftPct": 0.12, "confidenceInterval": [0.08, 0.16], "exposedConversions": 4500, "controlConversions": 4018, "significant": true, "ctvFloorCpm": 33.60}'::jsonb
  ),
  (
    'FL0001', 'IO010', 'attribution', 'ADSRV-70010',
    '{"attributionModel": "last_touch", "channels": [{"channel": "CTV", "attributedConversions": 3200, "share": 0.71}]}'::jsonb
  );

INSERT INTO public.buyer_agent_requests (
  proposal_id, buyer_name, product_code, impressions, proposed_cpm,
  currency_code, round, flight_start, flight_end, status, note
) VALUES
  (
    'PROP-1001', 'Harbor & Pine Agency', 'ADS_CTV_Impressions', 2000000, 20.00,
    'USD', 1, '2027-01-01', '2027-01-31', 'rejected',
    'Below CTV floor 33.60'
  ),
  (
    'PROP-1002', 'Harbor & Pine Agency', 'ADS_CTV_Impressions', 2000000, 33.60,
    'USD', 2, '2027-01-01', '2027-01-31', 'escalated',
    'At floor — escalates to seller'
  );