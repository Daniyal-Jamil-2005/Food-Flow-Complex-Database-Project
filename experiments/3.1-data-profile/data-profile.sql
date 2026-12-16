WITH restaurant_orders AS (
  SELECT restaurant_id, count(*) AS order_count
  FROM orders
  GROUP BY restaurant_id
), ranked AS (
  SELECT restaurant_id, order_count,
         row_number() OVER (ORDER BY order_count DESC, restaurant_id) AS popularity_rank
  FROM restaurant_orders
), totals AS (
  SELECT sum(order_count) AS all_orders FROM restaurant_orders
)
SELECT count(*) FILTER (WHERE popularity_rank <= 15) AS top_1_percent_keys,
       sum(order_count) FILTER (WHERE popularity_rank <= 15) AS hot_orders,
       all_orders,
       round(100.0 * sum(order_count) FILTER (WHERE popularity_rank <= 15) / all_orders, 2) AS hot_order_percent
FROM ranked, totals
GROUP BY all_orders;

SELECT 'customers' AS table_name, count(*) AS rows FROM customers
UNION ALL SELECT 'restaurants', count(*) FROM restaurants
UNION ALL SELECT 'menu_items', count(*) FROM menu_items
UNION ALL SELECT 'delivery_riders', count(*) FROM delivery_riders
UNION ALL SELECT 'orders', count(*) FROM orders
UNION ALL SELECT 'order_items', count(*) FROM order_items
UNION ALL SELECT 'payments', count(*) FROM payments
UNION ALL SELECT 'deliveries', count(*) FROM deliveries
UNION ALL SELECT 'vouchers', count(*) FROM vouchers
UNION ALL SELECT 'redemptions', count(*) FROM redemptions
ORDER BY table_name;
