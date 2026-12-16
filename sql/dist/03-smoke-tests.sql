\set ON_ERROR_STOP on
BEGIN;
UPDATE orders SET total_amount = total_amount WHERE city_id = 2 AND order_id = 60001;
UPDATE vouchers SET redeemed_count = redeemed_count WHERE voucher_id = 1;
INSERT INTO redemptions(city_id, redemption_id, voucher_id, order_id, customer_id)
VALUES (2, 900000000, 1, 999999, 1);
SELECT city_id, order_id FROM orders WHERE city_id = 2 AND order_id = 60001;
SELECT voucher_id, redeemed_count FROM vouchers WHERE voucher_id = 1;
ROLLBACK;

SELECT city_id, count(*) AS orders, sum(total_amount)::numeric(16,2) AS sales
FROM orders
GROUP BY city_id
ORDER BY city_id;
