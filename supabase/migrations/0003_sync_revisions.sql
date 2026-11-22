-- Sync support: per-row revisions, server-recorded tombstones, atomic push and consistent pull.
-- Clients never compare clocks. Every write bumps `rev` (global sequence); a client updates or
-- deletes a row only if the revision it last saw is still current (compare-and-swap).

create sequence if not exists public.sync_rev_seq;

alter table public.bags          add column if not exists rev bigint not null default nextval('public.sync_rev_seq');
alter table public.goals         add column if not exists rev bigint not null default nextval('public.sync_rev_seq');
alter table public.alerts        add column if not exists rev bigint not null default nextval('public.sync_rev_seq');
alter table public.sales         add column if not exists rev bigint not null default nextval('public.sync_rev_seq');
alter table public.zakat_records add column if not exists rev bigint not null default nextval('public.sync_rev_seq');

-- Existing trigger on bags/goals/alerts: keep the owner lock and updated_at, add the revision bump.
create or replace function public.forbid_owner_change() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.owner_id is distinct from old.owner_id then
    raise exception 'owner_id is immutable';
  end if;
  new.updated_at = now();
  new.rev = nextval('public.sync_rev_seq');
  return new;
end $$;

-- Deleted rows are remembered so an old client cannot mistake "missing" for "never existed".
create table if not exists public.sync_tombstones (
  owner_id uuid not null references auth.users (id) on delete cascade,
  tbl text not null check (tbl in ('bags','goals','alerts','sales','zakat_records')),
  row_id text not null,
  rev bigint not null default nextval('public.sync_rev_seq'),
  deleted_at timestamptz not null default now(),
  primary key (owner_id, tbl, row_id)
);
alter table public.sync_tombstones enable row level security;
revoke all on public.sync_tombstones from anon, authenticated;
grant select on public.sync_tombstones to authenticated;
drop policy if exists sync_tombstones_select on public.sync_tombstones;
create policy sync_tombstones_select on public.sync_tombstones for select to authenticated using ((select auth.uid()) = owner_id);

create or replace function public.sync_record_tombstone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- Account deletion cascades through here: the user row is already gone, record nothing.
  if exists (select 1 from auth.users u where u.id = old.owner_id) then
    insert into public.sync_tombstones (owner_id, tbl, row_id) values (old.owner_id, tg_table_name, old.id)
    on conflict (owner_id, tbl, row_id) do update set rev = nextval('public.sync_rev_seq'), deleted_at = now();
  end if;
  return old;
end $$;

create or replace function public.sync_clear_tombstone() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.sync_tombstones where owner_id = new.owner_id and tbl = tg_table_name and row_id = new.id;
  return new;
end $$;

revoke all on function public.sync_record_tombstone() from public, anon, authenticated;
revoke all on function public.sync_clear_tombstone() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array['bags','goals','alerts','sales','zakat_records'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_tombstone_del', t);
    execute format('create trigger %I after delete on public.%I for each row execute function public.sync_record_tombstone()', t || '_tombstone_del', t);
    execute format('drop trigger if exists %I on public.%I', t || '_tombstone_ins', t);
    execute format('create trigger %I after insert on public.%I for each row execute function public.sync_clear_tombstone()', t || '_tombstone_ins', t);
  end loop;
end $$;

-- One consistent snapshot of everything the caller owns (single statement). Money as text.
create or replace function public.sync_pull() returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'bags', coalesce((select jsonb_agg(to_jsonb(x) || jsonb_build_object(
        'weight_grams', x.weight_grams::text, 'paid_egp_per_gram', x.paid_egp_per_gram::text,
        'making_paid_egp', x.making_paid_egp::text) order by x.id)
      from public.bags x where x.owner_id = auth.uid()), '[]'::jsonb),
    'goals', coalesce((select jsonb_agg(to_jsonb(x) || jsonb_build_object('target_grams', x.target_grams::text) order by x.id)
      from public.goals x where x.owner_id = auth.uid()), '[]'::jsonb),
    'alerts', coalesce((select jsonb_agg(to_jsonb(x) || jsonb_build_object(
        'threshold_egp', x.threshold_egp::text, 'change_pct', x.change_pct::text) order by x.id)
      from public.alerts x where x.owner_id = auth.uid()), '[]'::jsonb),
    'sales', coalesce((select jsonb_agg(to_jsonb(x) || jsonb_build_object(
        'sold_grams', x.sold_grams::text, 'gross_egp', x.gross_egp::text, 'fees_egp', x.fees_egp::text,
        'cost_basis_egp', x.cost_basis_egp::text, 'realized_profit_egp', x.realized_profit_egp::text) order by x.id)
      from public.sales x where x.owner_id = auth.uid()), '[]'::jsonb),
    'zakat_records', coalesce((select jsonb_agg(to_jsonb(x) order by x.id)
      from public.zakat_records x where x.owner_id = auth.uid()), '[]'::jsonb),
    'tombstones', coalesce((select jsonb_agg(jsonb_build_object('tbl', s.tbl, 'id', s.row_id, 'rev', s.rev))
      from public.sync_tombstones s where s.owner_id = auth.uid()), '[]'::jsonb),
    'complete', true
  );
$$;

-- Atomic push. changes: [{tbl, op: insert|update|delete, id, base_rev, row}].
-- All or nothing: if any change loses its compare-and-swap, nothing is applied and the
-- conflicting ids come back so the client can pull and resolve.
create or replace function public.sync_push(changes jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  uid uuid := auth.uid();
  c jsonb; t text; op text; rid text; base bigint; r jsonb;
  cols text; n int; ex boolean; newrev bigint;
  conflicts jsonb := '[]'::jsonb; revs jsonb := '[]'::jsonb;
begin
  if uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if jsonb_typeof(changes) <> 'array' then raise exception 'changes must be an array'; end if;
  begin
    for c in select * from jsonb_array_elements(changes) loop
      t := c->>'tbl'; op := c->>'op'; rid := c->>'id'; base := nullif(c->>'base_rev', '')::bigint; r := c->'row';
      if t is null or t not in ('bags','goals','alerts','sales','zakat_records') then raise exception 'bad table'; end if;
      if rid is null or rid = '' then raise exception 'bad id'; end if;
      if op = 'insert' then
        select string_agg(quote_ident(k), ',') into cols
          from jsonb_object_keys(r || jsonb_build_object('id', rid)) k
          where k in (select column_name from information_schema.columns where table_schema = 'public' and table_name = t)
            and k not in ('owner_id', 'rev');
        begin
          execute format('insert into public.%1$I (owner_id, %2$s) select $1, %2$s from jsonb_populate_record(null::public.%1$I, $2)', t, cols)
            using uid, (r || jsonb_build_object('id', rid));
        exception when unique_violation then
          conflicts := conflicts || jsonb_build_object('tbl', t, 'id', rid, 'reason', 'exists');
          continue;
        end;
      elsif op = 'update' then
        if t in ('sales', 'zakat_records') then raise exception 'snapshot tables are insert-only'; end if;
        if base is null then raise exception 'update needs base_rev'; end if;
        select string_agg(quote_ident(k), ',') into cols
          from jsonb_object_keys(r) k
          where k in (select column_name from information_schema.columns where table_schema = 'public' and table_name = t)
            and k not in ('owner_id', 'rev', 'id', 'created_at');
        execute format('update public.%1$I set (%2$s) = (select %2$s from jsonb_populate_record(null::public.%1$I, $2)) where owner_id = $1 and id = $3 and rev = $4', t, cols)
          using uid, r, rid, base;
        get diagnostics n = row_count;
        if n = 0 then
          conflicts := conflicts || jsonb_build_object('tbl', t, 'id', rid, 'reason', 'changed');
          continue;
        end if;
      elsif op = 'delete' then
        if base is null then raise exception 'delete needs base_rev'; end if;
        execute format('delete from public.%I where owner_id = $1 and id = $2 and rev = $3', t) using uid, rid, base;
        get diagnostics n = row_count;
        if n = 0 then
          execute format('select exists (select 1 from public.%I where owner_id = $1 and id = $2)', t) into ex using uid, rid;
          if ex then conflicts := conflicts || jsonb_build_object('tbl', t, 'id', rid, 'reason', 'changed'); end if;
        end if;
        continue;
      else
        raise exception 'bad op';
      end if;
      execute format('select rev from public.%I where owner_id = $1 and id = $2', t) into newrev using uid, rid;
      revs := revs || jsonb_build_object('tbl', t, 'id', rid, 'rev', newrev);
    end loop;
    if jsonb_array_length(conflicts) > 0 then
      raise exception 'sync conflict' using errcode = 'SY001';
    end if;
  exception when sqlstate 'SY001' then
    return jsonb_build_object('ok', false, 'conflicts', conflicts);
  end;
  return jsonb_build_object('ok', true, 'revs', revs);
end $$;

revoke all on function public.sync_pull() from public, anon;
revoke all on function public.sync_push(jsonb) from public, anon;
grant execute on function public.sync_pull() to authenticated;
grant execute on function public.sync_push(jsonb) to authenticated;
