CREATE OR REPLACE VIEW v_city_sales AS
SELECT c.city_id, c.name AS city, r.restaurant_id, r.name AS restaurant,
       count(o.order_id) AS paid_orders, sum(o.total_amount) AS sales
FROM orders o
JOIN cities c ON c.city_id = o.city_id
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
WHERE o.status IN ('paid', 'delivered')
GROUP BY c.city_id, c.name, r.restaurant_id, r.name;

CREATE OR REPLACE VIEW v_open_deliveries AS
SELECT d.delivery_id, d.order_id, d.city_id, d.rider_id, d.status, d.status_ts
FROM deliveries d
WHERE d.status NOT IN ('delivered', 'cancelled');

CREATE OR REPLACE FUNCTION order_total(p_order_id bigint)
RETURNS numeric(12,2)
LANGUAGE sql
STABLE
AS $$
  SELECT coalesce(sum(quantity * unit_price), 0)::numeric(12,2)
  FROM order_items
  WHERE order_id = p_order_id;
$$;

CREATE OR REPLACE FUNCTION guard_stock_qty()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.stock_qty < 0 THEN
    RAISE EXCEPTION 'Stock cannot become negative for item %', NEW.item_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_stock_guard ON menu_items;
CREATE TRIGGER trg_stock_guard
BEFORE UPDATE OF stock_qty ON menu_items
FOR EACH ROW EXECUTE FUNCTION guard_stock_qty();

CREATE OR REPLACE FUNCTION audit_payment_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO payment_audit(payment_id, action, old_status, new_status)
  VALUES (NEW.payment_id, TG_OP, CASE WHEN TG_OP = 'UPDATE' THEN OLD.status END, NEW.status);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_payment_audit ON payments;
CREATE TRIGGER trg_payment_audit
AFTER INSERT OR UPDATE ON payments
FOR EACH ROW EXECUTE FUNCTION audit_payment_change();

CREATE OR REPLACE FUNCTION guard_delivery_status()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.status_rank < OLD.status_rank
     OR (NEW.status_rank = OLD.status_rank AND NEW.status_ts < OLD.status_ts) THEN
    RAISE EXCEPTION 'Delivery % cannot move backwards', OLD.delivery_id;
  END IF;
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_delivery_status_guard ON deliveries;
CREATE TRIGGER trg_delivery_status_guard
BEFORE UPDATE OF status, status_rank, status_ts ON deliveries
FOR EACH ROW EXECUTE FUNCTION guard_delivery_status();

CREATE OR REPLACE PROCEDURE place_order(
  IN p_city_id integer,
  IN p_customer_id bigint,
  IN p_restaurant_id bigint,
  IN p_items jsonb,
  IN p_idempotency_key text,
  OUT p_order_id bigint
)
LANGUAGE plpgsql
AS $$
DECLARE
  v_item jsonb;
  v_item_id bigint;
  v_quantity integer;
  v_unit_price numeric(12,2);
  v_total numeric(12,2) := 0;
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Order must contain at least one item';
  END IF;

  SELECT payment.order_id INTO p_order_id
  FROM payments payment
  WHERE payment.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    RETURN;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM customers
    WHERE city_id = p_city_id AND customer_id = p_customer_id
  ) THEN
    RAISE EXCEPTION 'Customer % is not registered in city %', p_customer_id, p_city_id;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM restaurants
    WHERE city_id = p_city_id AND restaurant_id = p_restaurant_id AND active
  ) THEN
    RAISE EXCEPTION 'Restaurant % is not active in city %', p_restaurant_id, p_city_id;
  END IF;

  p_order_id := nextval(pg_get_serial_sequence('orders', 'order_id'));
  INSERT INTO orders(order_id, city_id, customer_id, restaurant_id, status, total_amount)
  VALUES (p_order_id, p_city_id, p_customer_id, p_restaurant_id, 'pending', 0);

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
    v_item_id := (v_item ->> 'item_id')::bigint;
    v_quantity := (v_item ->> 'quantity')::integer;
    IF v_quantity IS NULL OR v_quantity <= 0 THEN
      RAISE EXCEPTION 'Quantity must be positive for item %', v_item_id;
    END IF;

    SELECT price INTO v_unit_price
    FROM menu_items
    WHERE city_id = p_city_id AND item_id = v_item_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Item % is not available in city %', v_item_id, p_city_id;
    END IF;

    UPDATE menu_items
    SET stock_qty = stock_qty - v_quantity, version = version + 1
    WHERE city_id = p_city_id AND item_id = v_item_id AND stock_qty >= v_quantity;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Insufficient stock for item %', v_item_id;
    END IF;

    INSERT INTO order_items(order_id, item_id, quantity, unit_price)
    VALUES (p_order_id, v_item_id, v_quantity, v_unit_price);

    v_total := v_total + (v_quantity * v_unit_price);
  END LOOP;

  UPDATE orders SET status = 'paid', total_amount = v_total WHERE order_id = p_order_id;
  INSERT INTO payments(payment_id, order_id, idempotency_key, amount, status)
  VALUES (nextval(pg_get_serial_sequence('payments', 'payment_id')), p_order_id,
          p_idempotency_key, v_total, 'paid');
END;
$$;

CREATE OR REPLACE PROCEDURE redeem_voucher(
  IN p_voucher_id bigint,
  IN p_city_id integer,
  IN p_order_id bigint,
  IN p_customer_id bigint,
  OUT p_redemption_id bigint
)
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM orders
    WHERE order_id = p_order_id AND city_id = p_city_id AND customer_id = p_customer_id
  ) THEN
    RAISE EXCEPTION 'Order % does not belong to customer % in city %', p_order_id, p_customer_id, p_city_id;
  END IF;

  UPDATE vouchers
  SET redeemed_count = redeemed_count + 1
  WHERE voucher_id = p_voucher_id AND redeemed_count < max_redemptions;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Voucher % is unavailable or exhausted', p_voucher_id;
  END IF;

  p_redemption_id := nextval(pg_get_serial_sequence('redemptions', 'redemption_id'));
  INSERT INTO redemptions(redemption_id, voucher_id, city_id, order_id, customer_id)
  VALUES (p_redemption_id, p_voucher_id, p_city_id, p_order_id, p_customer_id);
END;
$$;
