\set ON_ERROR_STOP on
ALTER TABLE orders SET (autovacuum_enabled = false);
ANALYZE orders;
DELETE FROM orders WHERE order_id >= 900000000000;

INSERT INTO orders(order_id, city_id, customer_id, restaurant_id, status, total_amount, created_at)
SELECT 900000000000 + g, 1, 1, 1, 'cancelled', 100, now()
FROM generate_series(1, 20000) g;

SELECT 'stale statistics' AS state, n_live_tup, n_mod_since_analyze
FROM pg_stat_user_tables WHERE relname = 'orders';
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM orders WHERE status = 'cancelled';

ANALYZE orders;
SELECT 'updated statistics' AS state, n_live_tup, n_mod_since_analyze
FROM pg_stat_user_tables WHERE relname = 'orders';
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM orders WHERE status = 'cancelled';

DELETE FROM orders WHERE order_id >= 900000000000;
ALTER TABLE orders SET (autovacuum_enabled = true);
ANALYZE orders;
SELECT attname, n_distinct, most_common_vals
FROM pg_stats WHERE tablename = 'orders' AND attname = 'status';
