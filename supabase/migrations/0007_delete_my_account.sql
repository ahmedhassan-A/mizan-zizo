-- Account deletion (spec 4.5/7.8). DRAFT: NOT APPLIED to any live project. Applying it is a live schema change
-- and a destructive capability, so it waits for the owner's go-ahead.
-- The caller can only delete THEMSELVES (auth.uid()); no parameter, so no way to name another user.
-- All user rows go through ON DELETE CASCADE from auth.users (bags, goals, sales, alerts, zakat_records,
-- sync_tombstones). The service key is never used by the app: this runs as SECURITY DEFINER inside the database.
-- Rollback: drop function public.delete_my_account();  (does not restore deleted accounts)
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
