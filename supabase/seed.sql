-- Small demo seed (full delivery history loaded via scripts/supabase/load_delivery.py)

-- All 27 line items referenced by data/csv/delivery_daily.csv (from flights.csv + orders_ios.csv)
INSERT INTO public.adserver_line_items (
  ad_server_line_item_id, ad_server_order_id, flight_id, order_id, product_code,
  name, status, cost_per_unit_micro, start_date, end_date
) VALUES
  ('LI-80000', 'ADSRV-70010', 'FL0001', 'IO010', 'ADS_CTV_Impressions', 'FL0001 ADS_CTV_Impressions', 'READY', 35700000, '2026-02-01T00:00:00Z', '2026-05-02T23:59:59Z'),
  ('LI-80001', 'ADSRV-70010', 'FL0002', 'IO010', 'ADS_Display_Impressions', 'FL0002 ADS_Display_Impressions', 'READY', 10200000, '2026-02-01T00:00:00Z', '2026-05-02T23:59:59Z'),
  ('LI-80002', 'ADSRV-70012', 'FL0003', 'IO012', 'ADS_Native_Impressions', 'FL0003 ADS_Native_Impressions', 'READY', 13500000, '2026-06-01T00:00:00Z', '2026-07-31T23:59:59Z'),
  ('LI-80003', 'ADSRV-70013', 'FL0004', 'IO013', 'ADS_CTV_Impressions', 'FL0004 ADS_CTV_Impressions', 'READY', 42000000, '2026-06-01T00:00:00Z', '2026-07-31T23:59:59Z'),
  ('LI-80004', 'ADSRV-70014', 'FL0005', 'IO014', 'ADS_Video_Impressions', 'FL0005 ADS_Video_Impressions', 'READY', 18720000, '2026-05-01T00:00:00Z', '2026-06-30T23:59:59Z'),
  ('LI-80005', 'ADSRV-70017', 'FL0006', 'IO017', 'ADS_CTV_Impressions', 'FL0006 ADS_CTV_Impressions', 'READY', 42000000, '2026-08-01T00:00:00Z', '2026-11-29T23:59:59Z'),
  ('LI-80006', 'ADSRV-70018', 'FL0007', 'IO018', 'ADS_Video_Impressions', 'FL0007 ADS_Video_Impressions', 'READY', 22800000, '2026-08-01T00:00:00Z', '2026-09-30T23:59:59Z'),
  ('LI-80007', 'ADSRV-70019', 'FL0008', 'IO019', 'ADS_CTV_Impressions', 'FL0008 ADS_CTV_Impressions', 'READY', 42000000, '2026-02-01T00:00:00Z', '2026-05-02T23:59:59Z'),
  ('LI-80008', 'ADSRV-70019', 'FL0009', 'IO019', 'ADS_Display_Impressions', 'FL0009 ADS_Display_Impressions', 'READY', 12000000, '2026-02-01T00:00:00Z', '2026-05-02T23:59:59Z'),
  ('LI-80009', 'ADSRV-70020', 'FL0010', 'IO020', 'ADS_Video_Impressions', 'FL0010 ADS_Video_Impressions', 'READY', 21600000, '2026-02-01T00:00:00Z', '2026-04-02T23:59:59Z'),
  ('LI-80010', 'ADSRV-70025', 'FL0011', 'IO025', 'ADS_Video_Impressions', 'FL0011 ADS_Video_Impressions', 'READY', 18720000, '2026-10-01T00:00:00Z', '2027-01-29T23:59:59Z'),
  ('LI-80011', 'ADSRV-70033', 'FL0012', 'IO033', 'ADS_CTV_Impressions', 'FL0012 ADS_CTV_Impressions', 'READY', 42000000, '2026-08-01T00:00:00Z', '2026-10-30T23:59:59Z'),
  ('LI-80012', 'ADSRV-70042', 'FL0013', 'IO042', 'ADS_Native_Impressions', 'FL0013 ADS_Native_Impressions', 'READY', 12750000, '2026-10-01T00:00:00Z', '2026-12-30T23:59:59Z'),
  ('LI-80013', 'ADSRV-70043', 'FL0014', 'IO043', 'ADS_CTV_Impressions', 'FL0014 ADS_CTV_Impressions', 'READY', 42000000, '2026-09-01T00:00:00Z', '2026-10-31T23:59:59Z'),
  ('LI-80014', 'ADSRV-70044', 'FL0015', 'IO044', 'ADS_CTV_Impressions', 'FL0015 ADS_CTV_Impressions', 'READY', 35700000, '2026-04-01T00:00:00Z', '2026-07-30T23:59:59Z'),
  ('LI-80015', 'ADSRV-70044', 'FL0016', 'IO044', 'ADS_Display_Impressions', 'FL0016 ADS_Display_Impressions', 'READY', 10200000, '2026-04-01T00:00:00Z', '2026-07-30T23:59:59Z'),
  ('LI-80016', 'ADSRV-70047', 'FL0017', 'IO047', 'ADS_CTV_Impressions', 'FL0017 ADS_CTV_Impressions', 'READY', 42000000, '2026-06-01T00:00:00Z', '2026-08-30T23:59:59Z'),
  ('LI-80017', 'ADSRV-70047', 'FL0018', 'IO047', 'ADS_Display_Impressions', 'FL0018 ADS_Display_Impressions', 'READY', 12000000, '2026-06-01T00:00:00Z', '2026-08-30T23:59:59Z'),
  ('LI-80018', 'ADSRV-70050', 'FL0019', 'IO050', 'ADS_Video_Impressions', 'FL0019 ADS_Video_Impressions', 'READY', 20400000, '2026-01-01T00:00:00Z', '2026-03-02T23:59:59Z'),
  ('LI-80019', 'ADSRV-70051', 'FL0020', 'IO051', 'ADS_CTV_Impressions', 'FL0020 ADS_CTV_Impressions', 'READY', 42000000, '2026-10-01T00:00:00Z', '2027-01-29T23:59:59Z'),
  ('LI-80020', 'ADSRV-70051', 'FL0021', 'IO051', 'ADS_Display_Impressions', 'FL0021 ADS_Display_Impressions', 'READY', 12000000, '2026-10-01T00:00:00Z', '2027-01-29T23:59:59Z'),
  ('LI-80021', 'ADSRV-70054', 'FL0022', 'IO054', 'ADS_Native_Impressions', 'FL0022 ADS_Native_Impressions', 'READY', 15000000, '2026-04-01T00:00:00Z', '2026-06-30T23:59:59Z'),
  ('LI-80022', 'ADSRV-70055', 'FL0023', 'IO055', 'ADS_CTV_Impressions', 'FL0023 ADS_CTV_Impressions', 'READY', 42000000, '2026-10-01T00:00:00Z', '2026-12-30T23:59:59Z'),
  ('LI-80023', 'ADSRV-70055', 'FL0024', 'IO055', 'ADS_Display_Impressions', 'FL0024 ADS_Display_Impressions', 'READY', 12000000, '2026-10-01T00:00:00Z', '2026-12-30T23:59:59Z'),
  ('LI-80024', 'ADSRV-70057', 'FL0025', 'IO057', 'ADS_CTV_Impressions', 'FL0025 ADS_CTV_Impressions', 'READY', 42000000, '2026-03-01T00:00:00Z', '2026-04-30T23:59:59Z'),
  ('LI-80025', 'ADSRV-70057', 'FL0026', 'IO057', 'ADS_Display_Impressions', 'FL0026 ADS_Display_Impressions', 'READY', 12000000, '2026-03-01T00:00:00Z', '2026-04-30T23:59:59Z'),
  ('LI-80026', 'ADSRV-70059', 'FL0027', 'IO059', 'ADS_Native_Impressions', 'FL0027 ADS_Native_Impressions', 'READY', 13500000, '2026-09-01T00:00:00Z', '2026-11-30T23:59:59Z')
ON CONFLICT (ad_server_line_item_id) DO NOTHING;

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