-- View internal team users for the View connector (persona-based front door). One row per View employee who may use
-- the ask_view_sales_assistant tool. Identity is the email the user signs in with (Supabase email code); the persona is
-- passed to View_Sales_Assistant as a one-line message prefix. No CRM data is stored here.
-- RLS is on with NO policies on purpose: anon and authenticated get nothing; only the connector's secret (service) key
-- reads this table. Idempotent: safe to run more than once.
create table if not exists public.team_users (
  email text primary key check (email = lower(email)),
  display_name text not null,
  persona text not null check (persona in ('seller','sales_manager','ops','finance','executive')),
  business_unit text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.team_users enable row level security;
-- Belt and braces: no table privileges for client roles either (the service role bypasses RLS and keeps access).
revoke all on table public.team_users from anon, authenticated;

-- Test identities (fictional demo). seller@example.test is also the Bluepeak buyer in buyer_users on purpose:
-- one sign-in may hold a buyer identity and a team identity, and then sees both tools.
-- Editing this file does not change rows already stored in a live Supabase project.
-- Re-applying it only inserts these emails when they are missing (`on conflict do nothing`).
insert into public.team_users (email, display_name, persona, business_unit) values
  ('executive@example.test', 'Alex Rivera (Executive test)', 'executive', 'Leadership'),
  ('seller@example.test', 'Jordan Hale (Seller test)', 'seller', 'Sales')
  on conflict (email) do nothing;
