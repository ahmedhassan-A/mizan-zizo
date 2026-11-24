-- APPLIED to the dev project. Device push tokens: each user can see and write only their own rows. No personal data beyond the token.
-- Rollback: drop table public.device_tokens;
create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  platform text not null default 'android' check (platform in ('android','ios')),
  created_at timestamptz not null default now()
);
alter table public.device_tokens enable row level security;
create policy device_tokens_own_select on public.device_tokens for select to authenticated using (user_id = auth.uid());
create policy device_tokens_own_insert on public.device_tokens for insert to authenticated with check (user_id = auth.uid());
create policy device_tokens_own_update on public.device_tokens for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy device_tokens_own_delete on public.device_tokens for delete to authenticated using (user_id = auth.uid());
revoke all on public.device_tokens from anon;
grant select, insert, update, delete on public.device_tokens to authenticated;
revoke truncate, references, trigger on public.device_tokens from authenticated, anon;
