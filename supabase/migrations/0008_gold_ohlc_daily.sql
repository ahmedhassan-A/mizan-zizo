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
-- Claim table: bounds upstream calls under concurrent triggers (one claim per day; a failed claim can be retaken after 1 hour).
create table if not exists public.gold_ohlc_claims (
  day date primary key,
  claimed_at timestamptz not null default now()
);
alter table public.gold_ohlc_claims enable row level security;
create or replace function public.claim_gold_ohlc_day(d date) returns boolean
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into public.gold_ohlc_claims(day) values (d)
  on conflict (day) do update set claimed_at = now()
  where public.gold_ohlc_claims.claimed_at < now() - interval '1 hour'
    and not exists (select 1 from public.gold_ohlc_daily g where g.day = d);
  get diagnostics n = row_count;
  return n > 0;
end $$;
revoke all on function public.claim_gold_ohlc_day(date) from public, anon, authenticated;
grant execute on function public.claim_gold_ohlc_day(date) to service_role;
grant select, insert, update on public.gold_ohlc_claims to service_role;
