\set ON_ERROR_STOP on
\timing on
DROP TABLE IF EXISTS ship_orders;
DROP TABLE IF EXISTS ship_restaurants;
DROP TABLE IF EXISTS semijoin_keys;

CREATE TEMP TABLE ship_orders AS
SELECT city_id, order_id, restaurant_id, total_amount
FROM orders
WHERE created_at >= '2026-11-02 12:00:00+00'
  AND created_at < '2026-11-03 12:00:00+00';

CREATE TEMP TABLE ship_restaurants AS
SELECT restaurant_id, name FROM restaurants;

SELECT 'ship whole local join' AS strategy, count(*) AS joined_rows,
       sum(s.total_amount)::numeric(16,2) AS sales
FROM ship_orders s JOIN ship_restaurants r ON r.restaurant_id = s.restaurant_id;

CREATE TEMP TABLE semijoin_keys AS
SELECT DISTINCT o.restaurant_id
FROM orders o
WHERE o.created_at >= '2026-11-02 12:00:00+00'
  AND o.created_at < '2026-11-03 12:00:00+00';

SELECT 'semijoin reduction' AS strategy, count(*) AS joined_rows,
       sum(o.total_amount)::numeric(16,2) AS sales
FROM orders o
JOIN semijoin_keys k ON k.restaurant_id = o.restaurant_id
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
WHERE o.created_at >= '2026-11-02 12:00:00+00'
  AND o.created_at < '2026-11-03 12:00:00+00';

SELECT 'fragment and replicate reference table' AS strategy, count(*) AS joined_rows,
       sum(o.total_amount)::numeric(16,2) AS sales
FROM orders o
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
WHERE o.created_at >= '2026-11-02 12:00:00+00'
  AND o.created_at < '2026-11-03 12:00:00+00';

EXPLAIN (ANALYZE, BUFFERS)
SELECT o.city_id, r.name, count(*) AS orders, sum(o.total_amount) AS sales
FROM orders o
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
WHERE o.created_at >= '2026-11-02 12:00:00+00'
  AND o.created_at < '2026-11-03 12:00:00+00'
GROUP BY o.city_id, r.name;

SET citus.enable_repartition_joins = on;
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.city_id, cu.customer_id, count(*) AS orders
FROM orders o
JOIN customers cu ON cu.customer_id = o.customer_id
WHERE o.created_at >= '2026-11-02 12:00:00+00'
  AND o.created_at < '2026-11-03 12:00:00+00'
GROUP BY o.city_id, cu.customer_id
LIMIT 20;

SELECT pg_size_pretty(pg_total_relation_size('orders')) AS orders_total_size,
       pg_size_pretty(pg_total_relation_size('restaurants')) AS restaurants_total_size,
       (SELECT count(*) FROM orders WHERE created_at >= '2026-11-02 12:00:00+00' AND created_at < '2026-11-03 12:00:00+00') AS rows_in_one_day_window;
