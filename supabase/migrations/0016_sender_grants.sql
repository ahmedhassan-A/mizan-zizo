-- The push-alerts Edge Function runs as service_role, which had no table privileges on these tables (found on first dev run: db_read 500).
-- Least privilege: read alerts, update only last_triggered_at; read and delete device rows. No insert, no other columns.
-- Rollback: revoke select, update (last_triggered_at) on public.alerts from service_role; revoke select, delete on public.device_tokens from service_role;
grant select on public.alerts to service_role;
grant update (last_triggered_at) on public.alerts to service_role;
grant select, delete on public.device_tokens to service_role;
