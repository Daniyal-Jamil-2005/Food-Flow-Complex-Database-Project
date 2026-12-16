\set ON_ERROR_STOP on
BEGIN;
CALL place_order(1, 2, 1, '[{"item_id": 3, "quantity": 1}]'::jsonb, 'acid-savepoint-order', NULL);
SELECT order_id, status, total_amount FROM orders ORDER BY order_id DESC LIMIT 1;
SAVEPOINT order_saved;

\set ON_ERROR_STOP off
UPDATE menu_items SET stock_qty = -1 WHERE item_id = 3;
\set ON_ERROR_STOP on
ROLLBACK TO SAVEPOINT order_saved;

SELECT item_id, stock_qty FROM menu_items WHERE item_id = 3;
SELECT order_id, status, total_amount FROM orders ORDER BY order_id DESC LIMIT 1;
ROLLBACK;

SELECT count(*) AS acid_probe_rows_after_rollback FROM payments WHERE idempotency_key = 'acid-savepoint-order';
