-- Daily global gold OHLC (USD per troy ounce, UTC day) cached from gold-api.com. APPLIED to the dev project (lbonmgjnmdqcfabdregt) only; not to any production project.
-- Written only by the Edge Function gold-ohlc-daily (service role inside the function runtime). The app only reads.
-- Contains no personal data: world market candles, readable by anyone with the project's public key.
-- Rollback: drop table public.gold_ohlc_daily;
create table if not exists public.gold_ohlc_daily (
  day date primary key,                       -- UTC calendar day the candle covers
  symbol text not null default 'XAU',
  open numeric not null check (open > 0),
  high numeric not null check (high > 0),
  low numeric not null check (low > 0),
  close numeric not null check (close > 0),
  source text not null default 'gold-api.com',
  fetched_at timestamptz not null default now(),
  check (high >= low and high >= open and high >= close and low <= open and low <= close)
);
alter table public.gold_ohlc_daily enable row level security;
create policy gold_ohlc_read on public.gold_ohlc_daily for select to anon, authenticated using (true);
-- No insert/update/delete policy: only the service role (bypasses RLS) can write.
grant select on public.gold_ohlc_daily to anon, authenticated;
grant select, insert on public.gold_ohlc_daily to service_role; -- required: new tables are not auto-granted to API roles
