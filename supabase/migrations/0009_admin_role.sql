-- DRAFT, NOT APPLIED to any project. Owner-only admin role for the Mizan owner panel.
-- Design: a server-side allowlist table. No client-writable column grants admin; the app can only ASK
-- "am I admin?" through is_admin(). Admin rows are inserted manually by the project owner in the SQL
-- editor (service role), never through the API. Applying this and any admin write capability needs explicit owner approval.
-- Rollback: drop function public.is_admin(); drop table public.admin_users;
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;
-- No policies and no grants for anon/authenticated: the table is unreadable and unwritable through the API.
revoke all on public.admin_users from public, anon, authenticated;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admin_users a where a.user_id = auth.uid());
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;
-- Any future admin-only RPC must start with: if not public.is_admin() then raise exception 'forbidden'; end if;
-- and must be security definer with a fixed search_path. Global price override is NOT included in this draft.
