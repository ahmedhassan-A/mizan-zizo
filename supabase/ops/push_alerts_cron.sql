-- Applied once per project (dev applied from the dashboard SQL editor). No secret appears here.
-- Every 5 minutes: well inside gold-api (min 30 s between calls, free plan) and frankfurter (daily data) limits. Two upstream calls per run for metals, one for FX.
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'push_cron_secret')
where not exists (select 1 from vault.secrets where name = 'push_cron_secret');
select cron.schedule('push-alerts-evaluate', '*/5 * * * *', $$select net.http_post(
  url:='https://<PROJECT_REF>.supabase.co/functions/v1/push-alerts',
  headers:=jsonb_build_object('Content-Type','application/json','x-push-secret',(select decrypted_secret from vault.decrypted_secrets where name='push_cron_secret')),
  body:='{"mode":"evaluate"}'::jsonb,
  timeout_milliseconds:=30000)$$);
-- pg_net default timeout is 5000 ms: one cold-start run timed out client-side on dev (20:00 Cairo). To fix an existing job use cron.alter_job(jobid, command:=...).
