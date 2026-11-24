-- APPLIED to the dev project (Nov 24 18:53). Proof of receipt for device tokens.
-- A row is unconfirmed until the device echoes a nonce that the server delivered to that token over FCM (data-only).
-- A sender must target only confirmed rows with a fresh last_seen_at.
-- device_issue_challenge is server-side only (service_role): clients can never mint or read a nonce.
-- Rollback: drop the two functions; drop columns confirmed_at, challenge_hash, challenge_expires_at.
alter table public.device_tokens add column if not exists confirmed_at timestamptz;
alter table public.device_tokens add column if not exists challenge_hash bytea;
alter table public.device_tokens add column if not exists challenge_expires_at timestamptz;

create or replace function public.device_issue_challenge(p_token text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare nonce text := encode(extensions.gen_random_bytes(24), 'hex'); n int;
begin
  update public.device_tokens
    set challenge_hash = sha256(convert_to(nonce, 'utf8')), challenge_expires_at = now() + interval '10 minutes'
    where token = p_token and confirmed_at is null;
  get diagnostics n = row_count;
  if n = 0 then return null; end if;
  return nonce;
end;
$$;
revoke all on function public.device_issue_challenge(text) from public, anon, authenticated;
grant execute on function public.device_issue_challenge(text) to service_role;

create or replace function public.confirm_device_token(p_token text, p_secret text, p_nonce text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare n int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  update public.device_tokens
    set confirmed_at = now(), challenge_hash = null, challenge_expires_at = null
    where token = p_token and user_id = auth.uid()
      and secret_hash = sha256(convert_to(p_secret, 'utf8'))
      and challenge_hash = sha256(convert_to(p_nonce, 'utf8'))
      and challenge_expires_at > now();
  get diagnostics n = row_count;
  return n = 1;
end;
$$;
revoke all on function public.confirm_device_token(text, text, text) from public, anon;
grant execute on function public.confirm_device_token(text, text, text) to authenticated;
