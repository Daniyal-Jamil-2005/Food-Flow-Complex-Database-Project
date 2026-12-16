BEGIN;

CREATE TEMP TABLE smoke_results(test_name text, outcome text) ON COMMIT DROP;

DO $$
DECLARE
  v_order_id bigint;
  v_first_order_id bigint;
  v_redemption_id bigint;
  v_count integer;
  v_stock_before integer;
  v_stock integer;
  v_completed boolean;
  r record;
BEGIN
  SELECT stock_qty INTO v_stock_before FROM menu_items WHERE item_id = 1;

  CALL place_order(1, 1, 1, '[{"item_id": 1, "quantity": 1}]'::jsonb, 'smoke-order-success', v_order_id);
  v_first_order_id := v_order_id;
  CALL place_order(1, 1, 1, '[{"item_id": 1, "quantity": 1}]'::jsonb, 'smoke-order-success', v_order_id);

  IF v_order_id IS DISTINCT FROM v_first_order_id THEN
    RAISE EXCEPTION 'Order idempotency failed: retry returned order % instead of %', v_order_id, v_first_order_id;
  END IF;

  SELECT count(*) INTO v_count FROM orders WHERE order_id = v_first_order_id;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Order placement/idempotency failed';
  END IF;

  SELECT stock_qty INTO v_stock FROM menu_items WHERE item_id = 1;
  IF v_stock <> v_stock_before - 1 THEN
    RAISE EXCEPTION 'Expected stock % after one effective order, found %', v_stock_before - 1, v_stock;
  END IF;

  SELECT count(*) INTO v_count FROM payments WHERE idempotency_key = 'smoke-order-success';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Payment idempotency failed';
  END IF;

  INSERT INTO smoke_results VALUES ('order placement and payment retry', 'PASS');

  CALL redeem_voucher(1, 1, v_first_order_id, 1, v_redemption_id);
  INSERT INTO smoke_results VALUES ('voucher redemption', 'PASS');

  -- Insufficient stock must fail and roll back
  v_completed := false;
  BEGIN
    CALL place_order(1, 1, 1, '[{"item_id": 2, "quantity": 999999}]'::jsonb, 'smoke-insufficient-stock', v_order_id);
    v_completed := true;
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'Insufficient stock%' THEN
      INSERT INTO smoke_results VALUES ('insufficient stock rollback', 'PASS');
    ELSE
      RAISE;
    END IF;
  END;
  IF v_completed THEN
    RAISE EXCEPTION 'Insufficient stock test did not fail';
  END IF;

  -- Exhausted voucher must be rejected
  UPDATE vouchers SET redeemed_count = max_redemptions WHERE voucher_id = 2;
  v_completed := false;
  BEGIN
    CALL redeem_voucher(2, 1, v_first_order_id, 1, v_redemption_id);
    v_completed := true;
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'Voucher % exhausted' THEN
      INSERT INTO smoke_results VALUES ('voucher cap enforcement', 'PASS');
    ELSE
      RAISE;
    END IF;
  END;
  IF v_completed THEN
    RAISE EXCEPTION 'Exhausted voucher test did not fail';
  END IF;

  -- Delivery status must not move backwards
  v_completed := false;
  BEGIN
    UPDATE deliveries SET status = 'assigned', status_rank = 0 WHERE delivery_id = 1;
    v_completed := true;
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'Delivery % cannot move backwards' THEN
      INSERT INTO smoke_results VALUES ('late delivery event rejection', 'PASS');
    ELSE
      RAISE;
    END IF;
  END;
  IF v_completed THEN
    RAISE EXCEPTION 'Delivery regression test did not fail';
  END IF;

  FOR r IN SELECT test_name, outcome FROM smoke_results LOOP
    RAISE NOTICE '% : %', r.outcome, r.test_name;
  END LOOP;
END;
$$;

SELECT * FROM smoke_results;
ROLLBACK;