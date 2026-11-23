-- Per-asset savings goals (change approved by the user via WhatsApp on Nov 23 2026, relayed by the main agent).
-- asset_code is optional: NULL = legacy per-metal goal (counts pure grams of the whole metal), kept as is.
-- Additive only: no existing row is touched. Apply BEFORE any client with asset goals syncs: sync_push silently
-- drops keys that are not columns, so without this column an asset goal would come back as a legacy goal.
-- Rollback (only safe while no goal has asset_code set; otherwise that data would be lost):
--   alter table public.goals drop constraint if exists goals_asset_matches_metal;
--   alter table public.goals drop column if exists asset_code;
alter table public.goals
  add column if not exists asset_code text
  check (asset_code is null or asset_code in ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800'));

-- The asset must match the metal when present.
alter table public.goals drop constraint if exists goals_asset_matches_metal;
alter table public.goals
  add constraint goals_asset_matches_metal check (
    asset_code is null
    or (metal = 'GOLD' and asset_code like 'GOLD\_%')
    or (metal = 'SILVER' and asset_code like 'SILVER\_%'));
