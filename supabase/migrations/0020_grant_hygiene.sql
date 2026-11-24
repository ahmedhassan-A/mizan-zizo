-- Live inventory on dev (20:25) showed Supabase default privileges: anon/authenticated hold TRUNCATE, REFERENCES and TRIGGER on
-- the public tables. PostgREST does not issue TRUNCATE, so this is hardening, not a demonstrated exploit. Also pins search_path
-- on the two remaining functions that used `public`, and takes trigger functions off the callable surface.
-- Rollback: grant truncate, references, trigger on all tables in schema public to anon, authenticated; alter function ... set search_path = public.
do $$
declare t record;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('revoke truncate, references, trigger on public.%I from anon, authenticated', t.tablename);
  end loop;
end $$;
alter function public.is_admin() set search_path = '';
alter function public.claim_gold_ohlc_day(date) set search_path = '';
revoke execute on function public.forbid_owner_change() from public, anon, authenticated;
revoke execute on function public.forbid_snapshot_update() from public, anon, authenticated;
revoke execute on function public.forbid_sales_update() from public, anon, authenticated;
revoke execute on function public.cap_alerts_per_user() from public, anon, authenticated;
-- Future tables: stop Supabase default privileges from re-adding TRUNCATE/REFERENCES/TRIGGER for API roles.
-- Applies to objects later created by the role running this migration (postgres in the SQL editor). New migrations must still grant only what they need.
alter default privileges in schema public revoke truncate, references, trigger on tables from anon, authenticated;
