-- 0021 F14 hardening (reviewer finding F14): size and count caps on sync_push, an empty-column update guard,
-- and a size cap on zakat report_json (raw text length, not compressed storage size).
-- Additive and replaceable: sync_push keeps its signature and semantics for normal calls (a normal client push is far below the caps).
-- Rollback: re-apply the sync_push definition from 0003; alter table public.zakat_records drop constraint if exists zakat_report_json_size.
-- STATUS: applied to the dev project (lbonmgjnmdqcfabdregt) on 2026-11-25 under main's controlled-dev authorization, with this text
-- (comment lines aside; sha256 of the applied text was 8032ce65...b1a8). Verified there with SQL as a temporary synthetic auth user (deleted).
-- NOT applied to any other project. Rollback: see below.
-- The client chunks pushes at 200 ops keeping sale+bag together (lib/src/data/sync_engine.dart), so the 500 cap is a server backstop.
-- The client also packs by exact wire bytes (512KB per push, 64KB per change; kMaxPushBytes/kMaxChangeBytes) and quarantines larger units locally.
-- Client bounds are conservative against the 1.5x re-render worst case: report 40KB compact (<=60KB), change 64KB (<=96KB < 128KB), push 512KB (<=768KB < 1MB).
-- Server payload cap is 1MB = 1048576 bytes of changes::text (jsonb re-rendering adds spaces, hence the margin).
-- The SQL size checks run after the request body is parsed; they are not request-body DoS protection (that is the platform's limit).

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
  -- F14 caps: bounded work and payload per call (client batches larger pushes).
  if jsonb_array_length(changes) > 500 then raise exception 'sync_cap_changes: too many changes (max 500 per push)' using errcode = '54000'; end if;
  if octet_length(changes::text) > 1048576 then raise exception 'sync_cap_payload: changes payload too large (max 1 MB)' using errcode = '54000'; end if;
  begin
    for c in select * from jsonb_array_elements(changes) loop
      if octet_length(c::text) > 131072 then raise exception 'sync_cap_change: single change too large (max 128 KB)' using errcode = '54000'; end if;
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
        if cols is null then raise exception 'update has no known columns'; end if;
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

revoke all on function public.sync_push(jsonb) from public, anon;
grant execute on function public.sync_push(jsonb) to authenticated;

-- Tombstones: NO cap and NO pruning here. A cap would block lifetime deletes and an ON CONFLICT on an existing tombstone;
-- pruning is unsafe until the stale-client / full-resync boundary is proven. Tracked as open (F14 residual).

-- Zakat report JSON: new and updated rows capped at 64 KB of raw JSON text measured on jsonb::text, which re-renders with a space after ':' and ','; that is at most 1.5x the compact form for separators; the client also computes the rendered size itself (pgJsonbRenderedBytes, numbers expanded without exponent). NOT VALID so existing rows are not scanned or rejected.
alter table public.zakat_records drop constraint if exists zakat_report_json_size;
alter table public.zakat_records add constraint zakat_report_json_size check (octet_length(report_json::text) <= 65536) not valid;
