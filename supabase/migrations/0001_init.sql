-- Mizan: per-user data with row level security.
-- Applied on 2026-11-22 to Supabase project lbonmgjnmdqcfabdregt (eu-central-1, free plan) through the SQL editor.
-- RLS behaviour checked there by supabase/tests/rls_check.sql (see docs/COVERAGE-AUDIT.md).
-- Owner identity is the authenticated user id (auth.uid()), never the email.

create table public.bags (
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  asset_code text not null check (asset_code in ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800')),
  weight_grams numeric(18,6) not null check (weight_grams > 0),
  paid_egp_per_gram numeric(18,6) not null check (paid_egp_per_gram >= 0),
  making_paid_egp numeric(18,6) not null default 0 check (making_paid_egp >= 0),
  bought_at timestamptz not null,
  note text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (owner_id, id)
);

create table public.goals (
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  metal text not null check (metal in ('GOLD','SILVER')),
  target_grams numeric(18,6) not null check (target_grams > 0),
  name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (owner_id, id)
);

create table public.sales (
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  bag_id text not null,
  asset_code text not null check (asset_code in ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800')),
  sold_grams numeric(18,6) not null check (sold_grams > 0),
  gross_egp numeric(18,6) not null check (gross_egp >= 0),
  fees_egp numeric(18,6) not null default 0 check (fees_egp >= 0),
  cost_basis_egp numeric(18,6) not null,
  realized_profit_egp numeric(18,6) not null,
  sold_at timestamptz not null,
  created_at timestamptz not null default now(),
  primary key (owner_id, id)
);

create table public.alerts (
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  asset_code text not null,
  kind text not null check (kind in ('threshold','changePct')),
  direction text check (direction in ('above','below')),
  threshold_egp numeric(18,6) check (threshold_egp is null or threshold_egp > 0),
  change_pct numeric(8,4) check (change_pct is null or (change_pct > 0 and change_pct <= 50)),
  basis text not null default 'raw' check (basis in ('raw','buy','sell')),
  cooldown_min integer not null default 60 check (cooldown_min in (15,30,60,1440)),
  active boolean not null default true,
  last_triggered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (owner_id, id)
);

-- owner_id can never be reassigned, so a row cannot be moved into another user's scope.
create function public.forbid_owner_change() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.owner_id is distinct from old.owner_id then
    raise exception 'owner_id is immutable';
  end if;
  new.updated_at = now();
  return new;
end $$;

create trigger bags_owner_lock before update on public.bags for each row execute function public.forbid_owner_change();
create trigger goals_owner_lock before update on public.goals for each row execute function public.forbid_owner_change();
create trigger alerts_owner_lock before update on public.alerts for each row execute function public.forbid_owner_change();

alter table public.bags enable row level security;
alter table public.goals enable row level security;
alter table public.sales enable row level security;
alter table public.alerts enable row level security;

-- Guests (anon) get nothing; only authenticated users, and only their own rows.
revoke all on public.bags, public.goals, public.sales, public.alerts from anon;
grant select, insert, update, delete on public.bags, public.goals, public.sales, public.alerts to authenticated;

do $$
declare t text;
begin
  foreach t in array array['bags','goals','sales','alerts'] loop
    execute format('create policy %I_select on public.%I for select to authenticated using ((select auth.uid()) = owner_id)', t, t);
    execute format('create policy %I_insert on public.%I for insert to authenticated with check ((select auth.uid()) = owner_id)', t, t);
    execute format('create policy %I_update on public.%I for update to authenticated using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id)', t, t);
    execute format('create policy %I_delete on public.%I for delete to authenticated using ((select auth.uid()) = owner_id)', t, t);
  end loop;
end $$;
