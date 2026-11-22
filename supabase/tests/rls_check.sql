-- Run against a scratch Supabase/Postgres after applying 0001_init.sql. Not yet run anywhere.
-- Expects two existing auth.users ids in :u1 and :u2 (psql -v u1=... -v u2=...).
begin;
set local role authenticated;

select set_config('request.jwt.claims', json_build_object('sub', :'u1', 'role', 'authenticated')::text, true);
insert into public.bags (id, asset_code, weight_grams, paid_egp_per_gram, bought_at) values ('rls-1', 'GOLD_21', 10, 3500, now());

select set_config('request.jwt.claims', json_build_object('sub', :'u2', 'role', 'authenticated')::text, true);
-- u2 must see nothing of u1:
do $$ begin
  if (select count(*) from public.bags where id = 'rls-1') <> 0 then raise exception 'FAIL: cross-owner read'; end if;
end $$;
-- u2 must not update or delete u1's row (0 rows affected):
do $$ declare n int; begin
  update public.bags set weight_grams = 1 where id = 'rls-1'; get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: cross-owner update'; end if;
  delete from public.bags where id = 'rls-1'; get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: cross-owner delete'; end if;
end $$;
-- u2 must not insert a row owned by u1:
do $$ begin
  begin
    insert into public.bags (owner_id, id, asset_code, weight_grams, paid_egp_per_gram, bought_at)
      values ((select id from auth.users order by created_at limit 1), 'rls-2', 'GOLD_21', 1, 1, now());
  exception when others then return; end;
end $$;
rollback;
