SELECT o.order_id, o.total_amount,
       CASE
         WHEN o.total_amount < 1000 THEN 'small'
         WHEN o.total_amount < 3000 THEN 'medium'
         ELSE 'large'
       END AS order_size
FROM orders o
WHERE o.city_id = 1
ORDER BY o.order_id
LIMIT 25;

SELECT c.name AS city, r.name AS restaurant, o.order_id,
       round(extract(epoch FROM (d.status_ts - o.created_at)) / 60.0, 2) AS delivery_minutes
FROM orders o
JOIN customers cu ON cu.customer_id = o.customer_id
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
JOIN cities c ON c.city_id = o.city_id
JOIN deliveries d ON d.order_id = o.order_id
WHERE d.status = 'delivered'
ORDER BY delivery_minutes DESC
LIMIT 25;

SELECT cu.customer_id, cu.name, latest.total_amount, averages.average_total
FROM customers cu
JOIN orders latest ON latest.customer_id = cu.customer_id
JOIN LATERAL (
  SELECT avg(o.total_amount) AS average_total
  FROM orders o
  WHERE o.customer_id = cu.customer_id
) averages ON true
WHERE latest.created_at = (
  SELECT max(o.created_at)
  FROM orders o
  WHERE o.customer_id = cu.customer_id
)
AND latest.total_amount > averages.average_total
LIMIT 25;

SELECT r.restaurant_id, r.name, sum(o.total_amount) AS restaurant_sales
FROM restaurants r
JOIN orders o ON o.restaurant_id = r.restaurant_id
WHERE o.status IN ('paid', 'delivered')
GROUP BY r.restaurant_id, r.name
HAVING sum(o.total_amount) > (
  SELECT avg(restaurant_total)
  FROM (
    SELECT sum(total_amount) AS restaurant_total
    FROM orders
    WHERE status IN ('paid', 'delivered')
    GROUP BY restaurant_id
  ) national_restaurant_totals
)
ORDER BY restaurant_sales DESC
LIMIT 25;

SELECT city, restaurant, sales, size_tier
FROM (
  SELECT c.name AS city, r.name AS restaurant, sum(o.total_amount) AS sales,
         CASE WHEN sum(o.total_amount) > 1000000 THEN 'premium' ELSE 'standard' END AS size_tier,
         row_number() OVER (PARTITION BY c.city_id ORDER BY sum(o.total_amount) DESC) AS sales_rank
  FROM orders o
  JOIN cities c ON c.city_id = o.city_id
  JOIN restaurants r ON r.restaurant_id = o.restaurant_id
  WHERE o.status IN ('paid', 'delivered')
  GROUP BY c.city_id, r.name
) ranked
WHERE sales_rank <= 3
ORDER BY city, sales_rank;
