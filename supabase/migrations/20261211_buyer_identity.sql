-- View buyer identity (Supabase project qerrbhluxxnvoywrowfa). Only Salesforce Account Ids and a display label are stored,
-- no CRM data. RLS is on with no policies: only the connector's secret (service) key reads these tables.
create table if not exists buyer_orgs (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  buyer_type text not null check (buyer_type in ('advertiser','agency','direct_client')),
  created_at timestamptz default now()
);
create table if not exists buyer_accounts (
  id uuid primary key default gen_random_uuid(),
  buyer_org_id uuid not null references buyer_orgs(id) on delete cascade,
  sf_account_id text not null,          -- Salesforce Account Id (Revenue Cloud org)
  label text not null,                  -- name the buyer uses to refer to this account
  unique (buyer_org_id, sf_account_id)
);
create table if not exists buyer_users (
  id uuid primary key default gen_random_uuid(),
  buyer_org_id uuid not null references buyer_orgs(id) on delete cascade,
  email text not null unique,
  auth_user_id uuid references auth.users(id),
  active boolean not null default true,
  created_at timestamptz default now()
);
alter table buyer_orgs enable row level security;
alter table buyer_accounts enable row level security;
alter table buyer_users enable row level security;
-- No policies on purpose: anon and authenticated roles get nothing; the service key bypasses RLS.

insert into buyer_orgs (name, buyer_type) values
  ('Brightside Insurance','advertiser'),('Bluepeak Holdings','agency'),('Capricorn Coffee','direct_client')
  on conflict do nothing;
-- Seed accounts and users: see buyer-connector/scripts (Account Ids 001fj00002PY4rnAAD; 001fj00002PY4rbAAD, 001fj00002PY4rcAAD; 001fj00002PS4STAA1).
