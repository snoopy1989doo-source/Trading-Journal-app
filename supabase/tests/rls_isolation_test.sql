-- Cross-user Row Level Security (RLS) Isolation Verification Test (Spec §10 & §11)
-- Run inside Supabase SQL Editor or psql. Wrapped in BEGIN / ROLLBACK so no test data persists.

begin;

do $$
declare
  v_user_a uuid := '11111111-1111-1111-1111-111111111111';
  v_user_b uuid := '22222222-2222-2222-2222-222222222222';
  v_acc_a uuid;
  v_asset_a uuid;
  v_trade_a uuid;
  v_count int;
  v_blocked boolean;
begin
  -- 1. Create two auth users (triggers handle_new_user for both)
  insert into auth.users (id, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
  values
    (v_user_a, 'rls_user_a@example.test', 'x', now(), '{}'::jsonb, '{}'::jsonb, 'authenticated', 'authenticated'),
    (v_user_b, 'rls_user_b@example.test', 'x', now(), '{}'::jsonb, '{}'::jsonb, 'authenticated', 'authenticated');

  -- 2. Act as User A and create account, cash_flow, trade, close, change, target, limit
  perform set_config('request.jwt.claim.sub', v_user_a::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  set local role authenticated;

  insert into public.accounts (name) values ('Account A') returning id into v_acc_a;
  select id into v_asset_a from public.assets where symbol = 'XAUUSD' limit 1;
  assert v_asset_a is not null, 'Auto-seeded XAUUSD asset missing for User A';

  insert into public.cash_flows (account_id, type, amount, occurred_at)
  values (v_acc_a, 'deposit', 1000.00, now());

  insert into public.trades (account_id, asset_id, direction, lot, contract_size, open_time, entry_price, sl_initial)
  values (v_acc_a, v_asset_a, 'buy', 0.10, 100, now(), 2000.00, 1995.00)
  returning id into v_trade_a;

  insert into public.trade_closes (trade_id, closed_at, lot_closed, close_price, profit, label)
  values (v_trade_a, now(), 0.05, 2010.00, 50.00, 'tp1');

  insert into public.trade_changes (trade_id, changed_at, kind, old_value, new_value, is_breakeven)
  values (v_trade_a, now(), 'sl', 1995.00, 2000.00, true);

  insert into public.trade_targets (trade_id, level, price, lot_planned)
  values (v_trade_a, 1, 2010.00, 0.05);

  insert into public.trading_limits (account_id, period, kind, value, effective_from)
  values (v_acc_a, 'day', 'loss_pct', 3.0, now());

  -- 3. Switch to User B and verify COMPLETE isolation
  perform set_config('request.jwt.claim.sub', v_user_b::text, true);

  select count(*) into v_count from public.accounts where id = v_acc_a;
  assert v_count = 0, 'RLS FAIL: User B read User A accounts';

  select count(*) into v_count from public.cash_flows where account_id = v_acc_a;
  assert v_count = 0, 'RLS FAIL: User B read User A cash_flows';

  select count(*) into v_count from public.trades where id = v_trade_a;
  assert v_count = 0, 'RLS FAIL: User B read User A trades';

  select count(*) into v_count from public.trade_closes where trade_id = v_trade_a;
  assert v_count = 0, 'RLS FAIL: User B read User A trade_closes';

  select count(*) into v_count from public.trade_changes where trade_id = v_trade_a;
  assert v_count = 0, 'RLS FAIL: User B read User A trade_changes';

  select count(*) into v_count from public.trade_targets where trade_id = v_trade_a;
  assert v_count = 0, 'RLS FAIL: User B read User A trade_targets';

  select count(*) into v_count from public.trading_limits where account_id = v_acc_a;
  assert v_count = 0, 'RLS FAIL: User B read User A trading_limits';

  select count(*) into v_count from public.profiles where id = v_user_a;
  assert v_count = 0, 'RLS FAIL: User B read User A profile';

  -- User B cannot UPDATE User A rows
  update public.accounts set name = 'Hacked' where id = v_acc_a;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'RLS FAIL: User B updated User A account';

  -- User B cannot DELETE User A rows
  delete from public.trades where id = v_trade_a;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'RLS FAIL: User B deleted User A trade';

  -- User B cannot spoof user_id = User A on INSERT
  v_blocked := false;
  begin
    insert into public.accounts (user_id, name) values (v_user_a, 'Spoof');
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  assert v_blocked, 'RLS FAIL: User B inserted row with User A user_id';

  raise notice 'ALL RLS ISOLATION TESTS PASSED';
end;
$$;

rollback;
