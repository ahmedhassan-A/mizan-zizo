# Sync (local SQLite to Supabase)

Status at this commit: engine, REST store, wiring and UI exist and are unit tested. It has NOT been run against the live Supabase project or on a device.

## Design
- Local data stays the source the UI reads. `SyncEngine` (lib/src/data/sync_engine.dart) syncs one signed-in owner (`u:<uuid>`). Guest ("local") is refused.
- Bookkeeping tables, created idempotently, no change to existing tables: `sync_row` (per row: local and remote version at last sync) and `sync_tombstones` (local deletes waiting to be pushed, written by SQLite triggers).
- Pull first, completely, before any local write. If the pull fails nothing changes.
- Mutable tables (bags, goals, alerts): changed locally only -> push. Changed remotely only -> pull. Both -> newer wins. The comparison is device clock vs server clock, so clock skew can pick the wrong side. This is an estimate.
- Local delete is pushed until it succeeds. A remote edit newer than the delete keeps the row and brings it back.
- Remote delete (row we synced before, now missing): deleted locally, unless it was edited locally, then it is kept and pushed again.
- Sales and zakat records are snapshots: inserted once, never updated in either direction. Local delete is pushed. A remote copy that differs is ignored.
- Pulled rows are written by UPSERT (not REPLACE), so alert events are not cascade-deleted.
- A remote id that matches a local row of another owner on the same device is not written and is reported as a failure.
- `SupabaseRemoteStore` uses the user session with the publishable key only. Every request carries owner_id; RLS is the guard.
- Triggers: app start (if signed in), app resume, after sign-in, and the manual "sync now" button. There is no background or debounced sync after each edit yet.

## Known gaps
- Not tested against the live project or a device. The REST store test checks request shape only.
- Cloud has no tombstones: a delete done on another device is detected only because the row disappears from the pull. A device that was never synced cannot tell "never existed" from "deleted".
- Same-millisecond edits right after a sync may not be seen as changes (updated_at has ms precision).
- Guest ("local") data is not uploaded or merged on sign-in. It stays on the device.
- alert_events and valuation_snapshots are not synced (local only).
- Signing out keeps that account's rows on the device, hidden until sign-in.
- Password reset: the app sends the reset email. Setting the new password inside the app needs a deep link configured per platform and is not built.
