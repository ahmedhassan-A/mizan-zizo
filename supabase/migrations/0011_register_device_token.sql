-- SUPERSEDED by 0012: the takeover behaviour here was removed (a token string alone must not move a row between accounts).
-- APPLIED to the dev project (Nov 24 evening). A device token belongs to whichever signed-in user presents it (tokens are secret and device-bound).
-- This lets a second user on the same device take over a token left by the first, instead of failing under RLS.
-- Rollback: drop function public.register_device_token(text, text);
create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'bad token' using errcode = '22023';
  end if;
  insert into public.device_tokens (token, user_id, platform)
  values (p_token, auth.uid(), p_platform)
  on conflict (token) do update
    set user_id = auth.uid(), platform = excluded.platform, created_at = now();
end;
$$;
revoke all on function public.register_device_token(text, text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;
