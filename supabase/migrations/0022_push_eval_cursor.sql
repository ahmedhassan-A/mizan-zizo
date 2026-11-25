-- F8 fairness: bounded runs (40s budget, 10000 cap) used to restart from the top every time,
-- so rules past the budget window starved deterministically. This singleton cursor stores the
-- (owner_id, id) key of the last EVALUATED rule; the next run resumes after it, wrapping to the
-- top after a full pass. Service role only; no user data beyond the alert key it already owns.
-- Rollback: drop table public.push_eval_cursor;
-- Grants include insert so the function can recreate the singleton row when missing.
create table public.push_eval_cursor (
  id smallint primary key default 1 check (id = 1),
  owner_id uuid,
  rule_id text,
  scan_offset bigint not null default 0,
  version bigint not null default 0,
  updated_at timestamptz not null default now()
);
insert into public.push_eval_cursor (id, owner_id, rule_id) values (1, null, null);
revoke all on public.push_eval_cursor from public, anon, authenticated;
grant select, insert, update on public.push_eval_cursor to service_role;

-- Fail closed for clients: RLS enabled with NO policies, so anon/authenticated get nothing;
-- only service_role (which bypasses RLS) reads/writes the cursor.
alter table public.push_eval_cursor enable row level security;
-- Version-CAS: every write is WHERE id=1 AND version=<read version> with version+1, so the CAS
-- predicate never transports a client-chosen id, concurrent runs are serialized numerically, and
-- a poisoned (oversized/malicious) stored id cannot break the write path.
-- scan_offset: scan progress decoupled from delivery. Counts already-transported UNTRANSPORTABLE
-- rows in the keyset stream after the stored key, so an all-oversized window (or a hostile
-- oversized block ending at the read cap) still advances the scan instead of replaying forever.
-- Only untransportable rows are counted, so no servable rule can be skipped behind the offset.
-- NOTE: this file changed after an earlier review round; re-approve before applying.
-- If the function is deployed WITHOUT this migration, the cursor SELECT (which names
-- scan_offset) errors out entirely: every run degrades to a from-the-top read with cursor
-- writes DISABLED (read-error state) — alerting continues, fairness does not. Apply the
-- migration before/with the function deploy.
