-- SUPERSEDED by 0013 (the anon unregister-by-token here allowed a two-call takeover of a known token).
-- APPLIED to the dev project (Nov 24 18:38). Supersedes 0011 takeover behaviour; see below.
-- A token string alone must not move a row between accounts: registering a token that another account owns now FAILS.
-- The client rotates the FCM token (delete + get) before registering, so a legitimate new login on the same device gets a fresh token.
-- unregister_device_token lets whoever holds the token string delete its row (no session needed), so a signed-out device can clean up a stale row.
-- Deleting only removes a delivery route; it never grants one.
-- Rollback: restore 0011 body; drop function public.unregister_device_token(text);
create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare n int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'bad token' using errcode = '22023';
  end if;
  insert into public.device_tokens (token, user_id, platform)
  values (p_token, auth.uid(), p_platform)
  on conflict (token) do update set platform = excluded.platform
    where public.device_tokens.user_id = auth.uid();
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'token belongs to another account' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.register_device_token(text, text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;

create or replace function public.unregister_device_token(p_token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.device_tokens where token = p_token and length(p_token) >= 20;
$$;
revoke all on function public.unregister_device_token(text) from public;
grant execute on function public.unregister_device_token(text) to anon, authenticated;
