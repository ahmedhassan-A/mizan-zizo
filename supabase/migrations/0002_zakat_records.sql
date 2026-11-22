-- Saved zakat records: frozen snapshots. Owner can insert, read and delete; nobody can update.
-- Owner identity is auth.uid(). report_json is the versioned report schema (see ZakatReportData).
create table public.zakat_records (
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  saved_at timestamptz not null,
  due_text text not null,
  reached boolean not null,
  report_json jsonb not null check (jsonb_typeof(report_json) = 'object'),
  created_at timestamptz not null default now(),
  primary key (owner_id, id)
);

create function public.forbid_snapshot_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'zakat records are immutable snapshots';
end $$;

create trigger zakat_records_immutable before update on public.zakat_records
  for each row execute function public.forbid_snapshot_update();

alter table public.zakat_records enable row level security;
revoke all on public.zakat_records from anon;
grant select, insert, delete on public.zakat_records to authenticated;

create policy zakat_records_select on public.zakat_records for select to authenticated using ((select auth.uid()) = owner_id);
create policy zakat_records_insert on public.zakat_records for insert to authenticated with check ((select auth.uid()) = owner_id);
create policy zakat_records_delete on public.zakat_records for delete to authenticated using ((select auth.uid()) = owner_id);
