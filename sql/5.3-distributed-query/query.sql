\set ON_ERROR_STOP on
SELECT o.city_id, c.name AS city, r.restaurant_id, r.name AS restaurant,
       count(o.order_id) AS delivered_orders,
       sum(o.total_amount)::numeric(16,2) AS sales,
       round(avg(extract(epoch FROM (d.status_ts - o.created_at)) / 60.0), 2) AS average_delivery_minutes
FROM orders o
JOIN cities c ON c.city_id = o.city_id
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
JOIN customers cu ON cu.city_id = o.city_id AND cu.customer_id = o.customer_id
JOIN deliveries d ON d.city_id = o.city_id AND d.order_id = o.order_id
WHERE o.status = 'delivered'
GROUP BY o.city_id, c.name, r.restaurant_id, r.name
ORDER BY o.city_id, sales DESC;

EXPLAIN (ANALYZE, BUFFERS)
SELECT o.city_id, r.restaurant_id, count(*) AS delivered_orders, sum(o.total_amount) AS sales
FROM orders o
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
JOIN deliveries d ON d.city_id = o.city_id AND d.order_id = o.order_id
WHERE o.status = 'delivered'
GROUP BY o.city_id, r.restaurant_id;
