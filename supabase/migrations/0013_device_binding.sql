-- APPLIED to the dev project (Nov 24 18:46). Supersedes 0012: no anon unregister by token; device-secret binding.
-- Device possession: the app keeps a random per-install secret. The server stores only its sha256 next to the token.
--  * registering a token owned by another account fails; registering also releases this device's rows left by other accounts
--  * only the holder of the secret (or the row's owner session) can remove a row; a token string alone proves nothing
--  * last_seen_at is refreshed by the signed-in owner; a sender must skip rows older than its freshness bound
-- Direct INSERT/UPDATE by clients is removed: rows are written only through the RPCs.
-- Rollback: restore 0012 bodies; drop column secret_hash, last_seen_at.
alter table public.device_tokens add column if not exists secret_hash bytea not null;
alter table public.device_tokens add column if not exists last_seen_at timestamptz not null default now();
create index if not exists device_tokens_secret_hash_idx on public.device_tokens (secret_hash);

drop policy if exists device_tokens_own_insert on public.device_tokens;
drop policy if exists device_tokens_own_update on public.device_tokens;
revoke insert, update on public.device_tokens from authenticated;

drop function if exists public.register_device_token(text, text);
drop function if exists public.unregister_device_token(text);

create or replace function public.register_device_token(p_token text, p_secret text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare n int; h bytea;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'bad token' using errcode = '22023';
  end if;
  if p_secret is null or length(p_secret) < 32 or length(p_secret) > 256 then
    raise exception 'bad device secret' using errcode = '22023';
  end if;
  h := sha256(convert_to(p_secret, 'utf8'));
  delete from public.device_tokens where secret_hash = h and user_id <> auth.uid();
  insert into public.device_tokens (token, user_id, platform, secret_hash)
  values (p_token, auth.uid(), p_platform, h)
  on conflict (token) do update set platform = excluded.platform, last_seen_at = now()
    where public.device_tokens.user_id = auth.uid() and public.device_tokens.secret_hash = h;
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'token belongs to another account or device' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.register_device_token(text, text, text) from public, anon;
grant execute on function public.register_device_token(text, text, text) to authenticated;

create or replace function public.touch_device_token(p_token text, p_secret text)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.device_tokens set last_seen_at = now()
  where token = p_token and user_id = auth.uid() and secret_hash = sha256(convert_to(p_secret, 'utf8'))
    and auth.uid() is not null;
$$;
revoke all on function public.touch_device_token(text, text) from public, anon;
grant execute on function public.touch_device_token(text, text) to authenticated;

create or replace function public.release_device(p_secret text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.device_tokens
  where length(p_secret) >= 32 and secret_hash = sha256(convert_to(p_secret, 'utf8'));
$$;
revoke all on function public.release_device(text) from public;
grant execute on function public.release_device(text) to anon, authenticated;
