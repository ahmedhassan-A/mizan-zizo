-- DRAFT until applied. Abuse limits for device tokens.
--  * a user can hold at most 10 device rows (a flood cannot be used to reserve or spam tokens)
--  * unconfirmed rows older than 1 hour and rows not seen for 30 days are purged (squatting a known token is bounded to 1 hour,
--    and the real device recovers by rotating its token, which an attacker cannot guess)
-- Rollback: restore 0013 register body; drop function public.device_purge_stale();
create or replace function public.register_device_token(p_token text, p_secret text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare n int; h bytea; cnt int;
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
  select count(*) into cnt from public.device_tokens where user_id = auth.uid() and token <> p_token;
  if cnt >= 10 then
    raise exception 'too many devices' using errcode = '54000';
  end if;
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

create or replace function public.device_purge_stale()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare n int;
begin
  delete from public.device_tokens
  where (confirmed_at is null and created_at < now() - interval '1 hour')
     or last_seen_at < now() - interval '30 days';
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function public.device_purge_stale() from public, anon, authenticated;
grant execute on function public.device_purge_stale() to service_role;
