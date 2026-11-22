-- Executed 2026-11-22 in the Supabase SQL editor against project lbonmgjnmdqcfabdregt; all 7 checks returned true. Runs in one transaction and rolls back (test users are not kept).
begin;
create temp table rls_res(step text, ok boolean, detail text) on commit drop;
grant all on rls_res to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email) values
 ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','rls-a@test.invalid'),
 ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-000000000000','authenticated','authenticated','rls-b@test.invalid');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
insert into public.bags(id,asset_code,weight_grams,paid_egp_per_gram,bought_at) values ('b1','GOLD_21',10,3000,now());
insert into rls_res select 'A inserts own bag (owner defaults to uid)', (select count(*)=1 from public.bags where owner_id='00000000-0000-0000-0000-0000000000a1'), '';
do $$ begin
  begin
    insert into public.bags(owner_id,id,asset_code,weight_grams,paid_egp_per_gram,bought_at) values ('00000000-0000-0000-0000-0000000000b2','x','GOLD_21',1,1,now());
    insert into rls_res values ('A inserts row owned by B is rejected', false, 'insert succeeded');
  exception when others then
    insert into rls_res values ('A inserts row owned by B is rejected', true, sqlstate);
  end;
end $$;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}',true);
insert into rls_res select 'B cannot read A rows', (select count(*)=0 from public.bags), '';
with u as (update public.bags set note='hacked' where id='b1' returning 1) insert into rls_res select 'B cannot update A row', (select count(*)=0 from u), '';
with d as (delete from public.bags where id='b1' returning 1) insert into rls_res select 'B cannot delete A row', (select count(*)=0 from d), '';
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
do $$ begin
  begin
    update public.bags set owner_id='00000000-0000-0000-0000-0000000000b2' where id='b1';
    insert into rls_res values ('A cannot reassign owner_id', false, 'update succeeded');
  exception when others then
    insert into rls_res values ('A cannot reassign owner_id', true, sqlstate);
  end;
end $$;
reset role;
set local role anon;
do $$ begin
  begin
    perform count(*) from public.bags;
    insert into rls_res values ('anon cannot read bags', false, 'read succeeded');
  exception when others then
    insert into rls_res values ('anon cannot read bags', true, sqlstate);
  end;
end $$;
reset role;
select * from rls_res order by 1;
rollback;
