\set ON_ERROR_STOP on
SELECT 'orders horizontal completeness' AS check_name,
       (SELECT count(*) FROM orders) AS source_rows,
       (SELECT sum(city_rows) FROM (SELECT city_id, count(*) AS city_rows FROM orders GROUP BY city_id) f) AS reconstructed_rows;

SELECT 'orders horizontal disjointness' AS check_name,
       count(*) AS duplicate_city_order_keys
FROM (
  SELECT city_id, order_id FROM orders GROUP BY city_id, order_id HAVING count(*) > 1
) duplicates;

SELECT 'order_items derived city correctness' AS check_name,
       count(*) AS mismatched_rows
FROM order_items oi
LEFT JOIN orders o ON o.city_id = oi.city_id AND o.order_id = oi.order_id
WHERE o.order_id IS NULL;

SELECT 'customer vertical completeness' AS check_name,
       (SELECT count(*) FROM customers) AS source_rows,
       (SELECT count(*) FROM customer_core) AS core_rows,
       (SELECT count(*) FROM customer_contact) AS contact_rows;

SELECT 'customer vertical reconstruction' AS check_name,
       count(*) AS exact_reconstructed_rows
FROM customers c
JOIN customer_core cc ON cc.city_id = c.city_id AND cc.customer_id = c.customer_id
  AND cc.name = c.name AND cc.created_at = c.created_at
JOIN customer_contact ct ON ct.city_id = c.city_id AND ct.customer_id = c.customer_id
  AND ct.phone = c.phone AND ct.address = c.address;

SELECT 'customer vertical disjoint columns' AS check_name,
       count(*) AS non_key_shared_columns
FROM (
  SELECT column_name FROM information_schema.columns
  WHERE table_name = 'customer_core' AND column_name NOT IN ('city_id', 'customer_id')
  INTERSECT
  SELECT column_name FROM information_schema.columns
  WHERE table_name = 'customer_contact' AND column_name NOT IN ('city_id', 'customer_id')
) shared;

SELECT 'menu vertical completeness' AS check_name,
       (SELECT count(*) FROM menu_items) AS source_rows,
       (SELECT count(*) FROM menu_catalog) AS catalog_rows,
       (SELECT count(*) FROM menu_stock) AS stock_rows;

SELECT 'menu vertical reconstruction' AS check_name,
       count(*) AS exact_reconstructed_rows
FROM menu_items m
JOIN menu_catalog mc ON mc.city_id = m.city_id AND mc.item_id = m.item_id
  AND mc.restaurant_id = m.restaurant_id AND mc.name = m.name
  AND mc.price = m.price AND mc.is_deal = m.is_deal
JOIN menu_stock ms ON ms.city_id = m.city_id AND ms.item_id = m.item_id
  AND ms.stock_qty = m.stock_qty AND ms.version = m.version;

SELECT 'menu vertical disjoint columns' AS check_name,
       count(*) AS non_key_shared_columns
FROM (
  SELECT column_name FROM information_schema.columns
  WHERE table_name = 'menu_catalog' AND column_name NOT IN ('city_id', 'item_id')
  INTERSECT
  SELECT column_name FROM information_schema.columns
  WHERE table_name = 'menu_stock' AND column_name NOT IN ('city_id', 'item_id')
) shared;

WITH city_shards AS (
  SELECT shardid, result AS city_id
  FROM run_command_on_shards('customers', 'SELECT DISTINCT city_id::text FROM %s;')
  WHERE result ~ '^[0-9]+$'
)
SELECT c.name AS city, cs.nodename AS allocated_site, count(*) AS customer_rows
FROM customers cu
JOIN cities c ON c.city_id = cu.city_id
JOIN city_shards x ON x.city_id::smallint = cu.city_id
JOIN citus_shards cs ON cs.shardid = x.shardid
GROUP BY c.name, cs.nodename
ORDER BY c.name;
