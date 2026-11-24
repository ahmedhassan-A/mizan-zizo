-- Security hardening from the independent review of b4691a66 (F8, F10, F11).
-- Rollback: drop trigger sales_immutable on public.sales; grant update on public.sales to authenticated;
--           drop trigger alerts_cap on public.alerts; drop function public.forbid_sales_update(), public.cap_alerts_per_user();
--           (delete_my_account: re-run 0007 to restore the old search_path.)
-- F10: sales rows are insert-only (sync_push already refuses 'update' on sales). Direct REST PATCH could change figures without bumping rev.
revoke update on public.sales from authenticated;
create or replace function public.forbid_sales_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'sales are immutable records' using errcode = '42501';
end $$;
drop trigger if exists sales_immutable on public.sales;
create trigger sales_immutable before update on public.sales
  for each row execute function public.forbid_sales_update();
-- F8: bounded alert rules per user so one account cannot flood the evaluator. 200 is far above realistic use.
create or replace function public.cap_alerts_per_user() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (select count(*) from public.alerts where owner_id = new.owner_id) >= 200 then
    raise exception 'too many alerts' using errcode = '54000';
  end if;
  return new;
end $$;
drop trigger if exists alerts_cap on public.alerts;
create trigger alerts_cap before insert on public.alerts
  for each row execute function public.cap_alerts_per_user();
-- F11(4): qualified names, empty search_path.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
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
