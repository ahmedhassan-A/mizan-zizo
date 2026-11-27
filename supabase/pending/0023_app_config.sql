-- NOT APPLIED. Proposed for the owner's approval. Read-only config row the app selects with the anon key.
create table if not exists public.app_config (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.app_config enable row level security;
-- anyone may read; nobody but the service role may write (no insert/update/delete policies).
create policy app_config_read on public.app_config for select to anon, authenticated using (true);
revoke all on public.app_config from anon, authenticated;
grant select on public.app_config to anon, authenticated;
insert into public.app_config (key, value) values
  ('pricing', '{"fx_premium_pct": 3.2, "gold_spread_egp": 20, "pound_factor": 0.9975, "pound_spread_egp": 45.36, "buy_premium_pct": 0}')
on conflict (key) do nothing;
