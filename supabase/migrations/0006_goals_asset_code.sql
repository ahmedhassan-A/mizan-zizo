-- Per-asset savings goals (owner-approved change, Nov 23 2026 via the user's own channel).
-- asset_code is optional: NULL = legacy per-metal goal (counts pure grams of the whole metal), kept as is.
-- Not applied to the dev project yet. Apply BEFORE any client with asset goals syncs: sync_push silently
-- drops keys that are not columns, so without this column an asset goal would come back as a legacy goal.
alter table public.goals
  add column if not exists asset_code text
  check (asset_code is null or asset_code in ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800'));

-- The asset must match the metal when present.
alter table public.goals
  add constraint goals_asset_matches_metal check (
    asset_code is null
    or (metal = 'GOLD' and asset_code like 'GOLD\_%')
    or (metal = 'SILVER' and asset_code like 'SILVER\_%'));
