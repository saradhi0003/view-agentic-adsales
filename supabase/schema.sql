-- Optional Supabase schema for View external systems (fictional demo)
create table if not exists avails_forecast (
  id uuid primary key default gen_random_uuid(),
  product_code text not null,
  start_date date not null,
  end_date date not null,
  available_impressions bigint not null,
  updated_at timestamptz default now()
);

create table if not exists buyer_requests (
  id uuid primary key default gen_random_uuid(),
  buyer_name text not null,
  product_code text not null,
  proposed_cpm numeric(12,4),
  impressions bigint,
  outcome text,
  created_at timestamptz default now()
);