-- Cron auth for push-alerts without any plaintext secret in SQL history, repo or env:
-- the shared secret is generated INSIDE the database (vault) and read only by (a) the pg_cron job and (b) this check.
-- Rollback: select cron.unschedule('push-alerts-evaluate'); drop function public.push_cron_ok(text); delete from vault.secrets where name='push_cron_secret';
create or replace function public.push_cron_ok(p text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select p is not null and length(p) >= 32 and exists (
    select 1 from vault.decrypted_secrets
    where name = 'push_cron_secret' and sha256(convert_to(decrypted_secret, 'utf8')) = sha256(convert_to(p, 'utf8')));
$$;
revoke all on function public.push_cron_ok(text) from public, anon, authenticated;
grant execute on function public.push_cron_ok(text) to service_role;
grant usage on schema vault to service_role;
