-- Trading Journal List — Initial Schema & Row Level Security (Phase 1 / M1)
-- Project: https://supabase.com/dashboard/project/jmzdmdvtgsxugncmpjxv
-- Follows Spec Sections 4, 5, 10, 13.3, 14.2, 14.7, 14.8

create extension if not exists "pgcrypto";

-- ============================================================================
-- Helper trigger: auto-maintain updated_at
-- ============================================================================
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ============================================================================
-- 1. profiles
-- ============================================================================
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  user_id uuid not null default auth.uid() check (user_id = id),
  display_name text null,
  input_timezone text not null default 'Asia/Bangkok',
  display_timezone text not null default 'Asia/Bangkok',
  be_threshold_usd numeric(10, 2) not null default 1.00 check (be_threshold_usd >= 0),
  max_lot numeric(8, 2) null check (max_lot is null or max_lot > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 2. accounts
-- ============================================================================
create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  broker text not null default 'XM',
  platform text not null default 'MT5',
  account_type text null check (account_type in ('standard', 'ultra_low')),
  mt5_login text null,
  currency text not null default 'USD' check (currency = 'USD'),
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create index if not exists idx_accounts_user on public.accounts(user_id) where deleted_at is null;

create trigger trg_accounts_updated_at
  before update on public.accounts
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 3. cash_flows
-- ============================================================================
create table if not exists public.cash_flows (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete cascade,
  type text not null check (type in ('deposit', 'withdraw', 'transfer_in', 'transfer_out')),
  amount numeric(14, 2) not null check (amount > 0),
  occurred_at timestamptz not null,
  transfer_group_id uuid null,
  note text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create index if not exists idx_cash_flows_user_account_time
  on public.cash_flows(user_id, account_id, occurred_at) where deleted_at is null;
create index if not exists idx_cash_flows_transfer_group
  on public.cash_flows(transfer_group_id) where transfer_group_id is not null;

create trigger trg_cash_flows_updated_at
  before update on public.cash_flows
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 4. assets
-- ============================================================================
create table if not exists public.assets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  symbol text not null check (length(trim(symbol)) > 0),
  name text not null,
  contract_size numeric(14, 4) not null check (contract_size > 0),
  price_decimals int not null default 2 check (price_decimals between 0 and 8),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create unique index if not exists uq_assets_user_symbol
  on public.assets(user_id, upper(symbol)) where deleted_at is null;

create trigger trg_assets_updated_at
  before update on public.assets
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 5. trades (status & closing summary are ALWAYS derived from trade_closes)
-- ============================================================================
create table if not exists public.trades (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete cascade,
  asset_id uuid not null references public.assets(id),
  ticket text null,
  direction text not null check (direction in ('buy', 'sell')),
  lot numeric(8, 2) not null check (lot > 0),
  contract_size numeric(14, 4) not null check (contract_size > 0),
  open_time timestamptz not null,
  entry_price numeric(14, 5) not null check (entry_price > 0),
  sl_initial numeric(14, 5) null check (sl_initial is null or sl_initial > 0),
  tp_initial numeric(14, 5) null check (tp_initial is null or tp_initial > 0),
  group_id uuid null,
  be_marked boolean not null default false,
  followed_plan boolean null,
  emotion_before smallint null check (emotion_before is null or emotion_before between 1 and 5),
  reason text null,
  notes text null,
  limit_breach boolean not null default false,
  limit_breach_kinds text[] null,
  limit_breach_reason text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint chk_trades_initial_sl_tp check (
    (direction = 'buy'
      and (sl_initial is null or sl_initial < entry_price)
      and (tp_initial is null or tp_initial > entry_price))
    or
    (direction = 'sell'
      and (sl_initial is null or sl_initial > entry_price)
      and (tp_initial is null or tp_initial < entry_price))
  )
);

create unique index if not exists uq_trades_account_ticket
  on public.trades(account_id, ticket) where ticket is not null and deleted_at is null;
create index if not exists idx_trades_user_account_open
  on public.trades(user_id, account_id, open_time) where deleted_at is null;
create index if not exists idx_trades_group
  on public.trades(group_id) where group_id is not null and deleted_at is null;

create trigger trg_trades_updated_at
  before update on public.trades
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 6. trade_closes (Partial & full closes — Spec §14.2)
-- ============================================================================
create table if not exists public.trade_closes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  trade_id uuid not null references public.trades(id) on delete cascade,
  closed_at timestamptz not null,
  lot_closed numeric(8, 2) not null check (lot_closed > 0),
  close_price numeric(14, 5) not null check (close_price > 0),
  profit numeric(14, 2) not null,
  swap numeric(14, 2) not null default 0,
  commission numeric(14, 2) not null default 0,
  net_pnl numeric(14, 2) generated always as (profit + swap + commission) stored,
  label text not null default 'manual' check (label in ('tp1', 'tp2', 'tp3', 'manual', 'sl', 'breakeven', 'other')),
  note text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create index if not exists idx_trade_closes_trade
  on public.trade_closes(trade_id, closed_at) where deleted_at is null;
create index if not exists idx_trade_closes_user_time
  on public.trade_closes(user_id, closed_at) where deleted_at is null;

create trigger trg_trade_closes_updated_at
  before update on public.trade_closes
  for each row execute function public.set_updated_at();

-- Validate trade_closes: closed_at >= open_time and sum(lot_closed) <= trade.lot
create or replace function public.validate_trade_close()
returns trigger
language plpgsql
as $$
declare
  v_trade_lot numeric(8, 2);
  v_open_time timestamptz;
  v_other_closed numeric(8, 2);
begin
  if new.deleted_at is not null then
    return new;
  end if;

  select lot, open_time into v_trade_lot, v_open_time
  from public.trades
  where id = new.trade_id and deleted_at is null;

  if not found then
    raise exception 'Trade not found or deleted';
  end if;

  if new.closed_at < v_open_time then
    raise exception 'closed_at must be >= open_time';
  end if;

  select coalesce(sum(lot_closed), 0) into v_other_closed
  from public.trade_closes
  where trade_id = new.trade_id
    and deleted_at is null
    and id <> new.id;

  if (v_other_closed + new.lot_closed) > v_trade_lot then
    raise exception 'Total lot_closed (%) exceeds trade lot (%)', (v_other_closed + new.lot_closed), v_trade_lot;
  end if;

  return new;
end;
$$;

create trigger trg_trade_closes_validate
  before insert or update on public.trade_closes
  for each row execute function public.validate_trade_close();

-- Prevent reducing trade.lot below already closed lot
create or replace function public.validate_trade_lot_update()
returns trigger
language plpgsql
as $$
declare
  v_closed_lot numeric(8, 2);
begin
  if new.lot < old.lot then
    select coalesce(sum(lot_closed), 0) into v_closed_lot
    from public.trade_closes
    where trade_id = new.id and deleted_at is null;

    if new.lot < v_closed_lot then
      raise exception 'Trade lot (%) cannot be less than already closed lot (%)', new.lot, v_closed_lot;
    end if;
  end if;
  return new;
end;
$$;

create trigger trg_trades_validate_lot
  before update of lot on public.trades
  for each row execute function public.validate_trade_lot_update();

-- ============================================================================
-- 7. trade_changes (SL/TP modification history — Spec §4)
-- ============================================================================
create table if not exists public.trade_changes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  trade_id uuid not null references public.trades(id) on delete cascade,
  changed_at timestamptz not null,
  kind text not null check (kind in ('sl', 'tp')),
  old_value numeric(14, 5) null check (old_value is null or old_value > 0),
  new_value numeric(14, 5) null check (new_value is null or new_value > 0),
  is_breakeven boolean not null default false,
  note text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create index if not exists idx_trade_changes_trade_time
  on public.trade_changes(trade_id, changed_at) where deleted_at is null;

create trigger trg_trade_changes_updated_at
  before update on public.trade_changes
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 8. trade_targets (Planned TP1..TP3 — Spec §14.7)
-- ============================================================================
create table if not exists public.trade_targets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  trade_id uuid not null references public.trades(id) on delete cascade,
  level smallint not null check (level >= 1),
  price numeric(14, 5) not null check (price > 0),
  lot_planned numeric(8, 2) not null check (lot_planned > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create unique index if not exists uq_trade_targets_trade_level
  on public.trade_targets(trade_id, level) where deleted_at is null;

create trigger trg_trade_targets_updated_at
  before update on public.trade_targets
  for each row execute function public.set_updated_at();

-- Validate trade_targets direction and sum(lot_planned) <= trade.lot
create or replace function public.validate_trade_target()
returns trigger
language plpgsql
as $$
declare
  v_dir text;
  v_entry numeric(14, 5);
  v_lot numeric(8, 2);
  v_other_planned numeric(8, 2);
begin
  if new.deleted_at is not null then
    return new;
  end if;

  select direction, entry_price, lot into v_dir, v_entry, v_lot
  from public.trades
  where id = new.trade_id and deleted_at is null;

  if not found then
    raise exception 'Trade not found or deleted';
  end if;

  if (v_dir = 'buy' and new.price <= v_entry) or (v_dir = 'sell' and new.price >= v_entry) then
    raise exception 'Target price (%) is invalid for % entry (%)', new.price, v_dir, v_entry;
  end if;

  select coalesce(sum(lot_planned), 0) into v_other_planned
  from public.trade_targets
  where trade_id = new.trade_id
    and deleted_at is null
    and id <> new.id;

  if (v_other_planned + new.lot_planned) > v_lot then
    raise exception 'Total lot_planned (%) exceeds trade lot (%)', (v_other_planned + new.lot_planned), v_lot;
  end if;

  return new;
end;
$$;

create trigger trg_trade_targets_validate
  before insert or update on public.trade_targets
  for each row execute function public.validate_trade_target();

-- ============================================================================
-- 9. tags & trade_tags
-- ============================================================================
create table if not exists public.tags (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  kind text not null check (kind in ('mistake', 'setup', 'other')),
  color text not null default '#94A3B8',
  is_system boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create unique index if not exists uq_tags_user_name_kind
  on public.tags(user_id, lower(name), kind) where deleted_at is null;

create trigger trg_tags_updated_at
  before update on public.tags
  for each row execute function public.set_updated_at();

create table if not exists public.trade_tags (
  trade_id uuid not null references public.trades(id) on delete cascade,
  tag_id uuid not null references public.tags(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  primary key (trade_id, tag_id)
);

create trigger trg_trade_tags_updated_at
  before update on public.trade_tags
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 10. trading_limits (Append-only history — Spec §13.3 & §13.8)
-- ============================================================================
create table if not exists public.trading_limits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete cascade,
  period text not null check (period in ('day', 'week', 'month')),
  kind text not null check (kind in ('trades_opened', 'losing_trades', 'consecutive_losses', 'loss_pct', 'loss_usd')),
  value numeric(14, 4) not null check (value > 0),
  enabled boolean not null default true,
  warn_at_pct smallint not null default 80 check (warn_at_pct between 1 and 99),
  effective_from timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null
);

create index if not exists idx_trading_limits_lookup
  on public.trading_limits(user_id, account_id, period, kind, effective_from desc)
  where deleted_at is null;

-- Enforce append-only rule: editing a rule MUST insert a new row, never UPDATE in place
create or replace function public.prevent_trading_limits_update()
returns trigger
language plpgsql
as $$
begin
  raise exception 'trading_limits is append-only; insert a new row with effective_from instead of updating';
end;
$$;

create trigger trg_trading_limits_immutable
  before update on public.trading_limits
  for each row execute function public.prevent_trading_limits_update();

-- ============================================================================
-- Row Level Security (RLS) on ALL tables — Spec §4 & §10
-- ============================================================================
do $$
declare
  t text;
  tables text[] := array[
    'profiles',
    'accounts',
    'cash_flows',
    'assets',
    'trades',
    'trade_closes',
    'trade_changes',
    'trade_targets',
    'tags',
    'trade_tags',
    'trading_limits'
  ];
begin
  foreach t in array tables loop
    execute format('alter table public.%I enable row level security;', t);
    execute format('alter table public.%I force row level security;', t);

    execute format('drop policy if exists %I on public.%I;', t || '_select_own', t);
    execute format(
      'create policy %I on public.%I for select using (user_id = auth.uid());',
      t || '_select_own', t
    );

    execute format('drop policy if exists %I on public.%I;', t || '_insert_own', t);
    execute format(
      'create policy %I on public.%I for insert with check (user_id = auth.uid());',
      t || '_insert_own', t
    );

    execute format('drop policy if exists %I on public.%I;', t || '_update_own', t);
    execute format(
      'create policy %I on public.%I for update using (user_id = auth.uid()) with check (user_id = auth.uid());',
      t || '_update_own', t
    );

    execute format('drop policy if exists %I on public.%I;', t || '_delete_own', t);
    execute format(
      'create policy %I on public.%I for delete using (user_id = auth.uid());',
      t || '_delete_own', t
    );
  end loop;
end;
$$;

-- ============================================================================
-- Auto-seed defaults on new user registration (Profile, XAUUSD, System Tags)
-- ============================================================================
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, user_id, display_name)
  values (
    new.id,
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', split_part(new.email, '@', 1))
  )
  on conflict (id) do nothing;

  insert into public.assets (user_id, symbol, name, contract_size, price_decimals, is_active)
  values (new.id, 'XAUUSD', 'Gold / US Dollar', 100.0000, 2, true)
  on conflict do nothing;

  insert into public.tags (user_id, name, kind, color, is_system)
  values
    (new.id, 'FOMO', 'mistake', '#F59E0B', true),
    (new.id, 'Revenge Trading', 'mistake', '#EF4444', true),
    (new.id, 'Over Lot', 'mistake', '#F97316', true),
    (new.id, 'Over Trade', 'mistake', '#EC4899', true)
  on conflict do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============================================================================
-- Transactional RPCs (Spec §5 & §14.8)
-- ============================================================================

-- Atomic transfer between two accounts (creates 2 paired cash_flows rows)
create or replace function public.create_account_transfer(
  p_from_account_id uuid,
  p_to_account_id uuid,
  p_amount numeric(14, 2),
  p_occurred_at timestamptz,
  p_note text default null
)
returns uuid
language plpgsql
security invoker
as $$
declare
  v_group_id uuid := gen_random_uuid();
begin
  if p_from_account_id = p_to_account_id then
    raise exception 'Source and destination accounts must be different';
  end if;
  if p_amount <= 0 then
    raise exception 'Transfer amount must be > 0';
  end if;

  insert into public.cash_flows (user_id, account_id, type, amount, occurred_at, transfer_group_id, note)
  values
    (auth.uid(), p_from_account_id, 'transfer_out', p_amount, p_occurred_at, v_group_id, p_note),
    (auth.uid(), p_to_account_id, 'transfer_in', p_amount, p_occurred_at, v_group_id, p_note);

  return v_group_id;
end;
$$;

-- Atomic soft-delete of a transfer pair
create or replace function public.soft_delete_transfer(p_transfer_group_id uuid)
returns void
language plpgsql
security invoker
as $$
begin
  update public.cash_flows
  set deleted_at = now()
  where transfer_group_id = p_transfer_group_id
    and user_id = auth.uid()
    and deleted_at is null;
end;
$$;

-- Atomic partial/full close + optional move SL to BE (Spec §14.8)
create or replace function public.record_trade_close(
  p_trade_id uuid,
  p_closed_at timestamptz,
  p_lot_closed numeric(8, 2),
  p_close_price numeric(14, 5),
  p_profit numeric(14, 2),
  p_swap numeric(14, 2) default 0,
  p_commission numeric(14, 2) default 0,
  p_label text default 'manual',
  p_note text default null,
  p_move_sl_to_be boolean default false
)
returns uuid
language plpgsql
security invoker
as $$
declare
  v_close_id uuid;
  v_trade record;
  v_closed_after numeric(8, 2);
  v_current_sl numeric(14, 5);
begin
  select id, direction, lot, entry_price, sl_initial
  into v_trade
  from public.trades
  where id = p_trade_id
    and user_id = auth.uid()
    and deleted_at is null;

  if not found then
    raise exception 'Trade not found';
  end if;

  insert into public.trade_closes (
    user_id, trade_id, closed_at, lot_closed, close_price, profit, swap, commission, label, note
  )
  values (
    auth.uid(), p_trade_id, p_closed_at, p_lot_closed, p_close_price, p_profit, p_swap, p_commission, p_label, p_note
  )
  returning id into v_close_id;

  if p_move_sl_to_be then
    select coalesce(sum(lot_closed), 0) into v_closed_after
    from public.trade_closes
    where trade_id = p_trade_id and deleted_at is null;

    if (v_trade.lot - v_closed_after) > 0 then
      select coalesce(
        (select new_value from public.trade_changes
         where trade_id = p_trade_id and kind = 'sl' and deleted_at is null
         order by changed_at desc, created_at desc
         limit 1),
        v_trade.sl_initial
      ) into v_current_sl;

      insert into public.trade_changes (
        user_id, trade_id, changed_at, kind, old_value, new_value, is_breakeven, note
      )
      values (
        auth.uid(), p_trade_id, p_closed_at, 'sl', v_current_sl, v_trade.entry_price, true, 'Moved SL to BE on partial close'
      );
    end if;
  end if;

  return v_close_id;
end;
$$;

-- Atomic soft-delete of a trade and all its child records
create or replace function public.soft_delete_trade(p_trade_id uuid)
returns void
language plpgsql
security invoker
as $$
declare
  v_now timestamptz := now();
begin
  update public.trades set deleted_at = v_now
  where id = p_trade_id and user_id = auth.uid() and deleted_at is null;

  update public.trade_closes set deleted_at = v_now
  where trade_id = p_trade_id and user_id = auth.uid() and deleted_at is null;

  update public.trade_changes set deleted_at = v_now
  where trade_id = p_trade_id and user_id = auth.uid() and deleted_at is null;

  update public.trade_targets set deleted_at = v_now
  where trade_id = p_trade_id and user_id = auth.uid() and deleted_at is null;

  update public.trade_tags set deleted_at = v_now
  where trade_id = p_trade_id and user_id = auth.uid() and deleted_at is null;
end;
$$;
