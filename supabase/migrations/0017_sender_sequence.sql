-- The alerts update trigger bumps public.sync_rev_seq as the invoker; the sender (service_role) needs usage on it to write last_triggered_at.
-- Found on the first synthetic dev evaluation (claim denied 42501). Effect: a server-side last_triggered_at write gets a new sync revision, so clients pull it.
-- Rollback: revoke usage on sequence public.sync_rev_seq from service_role;
grant usage on sequence public.sync_rev_seq to service_role;
