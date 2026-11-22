-- Clients must not choose revisions. Updates already bump rev in forbid_owner_change (0003);
-- this closes direct INSERTs that carry an explicit rev.
create or replace function public.force_rev() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.rev = nextval('public.sync_rev_seq');
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['bags','goals','alerts','sales','zakat_records'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_force_rev', t);
    execute format('create trigger %I before insert on public.%I for each row execute function public.force_rev()', t || '_force_rev', t);
  end loop;
end $$;

revoke all on function public.force_rev() from public, anon, authenticated;
