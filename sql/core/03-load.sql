\set ON_ERROR_STOP on
\copy cities(city_id, code, name) FROM '/data/generated/cities.csv' WITH (FORMAT csv, HEADER true)
\copy restaurants(restaurant_id, city_id, name, address, active) FROM '/data/generated/restaurants.csv' WITH (FORMAT csv, HEADER true)
\copy customers(city_id, customer_id, name, phone, address, created_at) FROM '/data/generated/customers.csv' WITH (FORMAT csv, HEADER true)
\copy menu_items(city_id, item_id, restaurant_id, name, price, stock_qty, is_deal, version) FROM '/data/generated/menu_items.csv' WITH (FORMAT csv, HEADER true)
\copy delivery_riders(city_id, rider_id, name, phone, status) FROM '/data/generated/delivery_riders.csv' WITH (FORMAT csv, HEADER true)
\copy vouchers(voucher_id, code, description, discount_percent, max_redemptions, redeemed_count) FROM '/data/generated/vouchers.csv' WITH (FORMAT csv, HEADER true)
\copy orders(city_id, order_id, customer_id, restaurant_id, voucher_id, status, total_amount, created_at) FROM '/data/generated/orders.csv' WITH (FORMAT csv, HEADER true)
\copy order_items(order_id, item_id, quantity, unit_price) FROM PROGRAM 'cut -d, -f2- /data/generated/order_items.csv' WITH (FORMAT csv, HEADER true)
\copy payments(payment_id, order_id, idempotency_key, amount, status, created_at) FROM PROGRAM 'cut -d, -f2- /data/generated/payments.csv' WITH (FORMAT csv, HEADER true)
\copy deliveries(city_id, delivery_id, order_id, rider_id, status, status_rank, status_ts, updated_at) FROM '/data/generated/deliveries.csv' WITH (FORMAT csv, HEADER true)
\copy redemptions(city_id, redemption_id, voucher_id, order_id, customer_id, redeemed_at) FROM '/data/generated/redemptions.csv' WITH (FORMAT csv, HEADER true)

SELECT setval(pg_get_serial_sequence('restaurants', 'restaurant_id'), (SELECT max(restaurant_id) FROM restaurants), true);
SELECT setval(pg_get_serial_sequence('customers', 'customer_id'), (SELECT max(customer_id) FROM customers), true);
SELECT setval(pg_get_serial_sequence('menu_items', 'item_id'), (SELECT max(item_id) FROM menu_items), true);
SELECT setval(pg_get_serial_sequence('delivery_riders', 'rider_id'), (SELECT max(rider_id) FROM delivery_riders), true);
SELECT setval(pg_get_serial_sequence('vouchers', 'voucher_id'), (SELECT max(voucher_id) FROM vouchers), true);
SELECT setval(pg_get_serial_sequence('orders', 'order_id'), (SELECT max(order_id) FROM orders), true);
SELECT setval(pg_get_serial_sequence('payments', 'payment_id'), (SELECT max(payment_id) FROM payments), true);
SELECT setval(pg_get_serial_sequence('deliveries', 'delivery_id'), (SELECT max(delivery_id) FROM deliveries), true);
SELECT setval(pg_get_serial_sequence('redemptions', 'redemption_id'), (SELECT max(redemption_id) FROM redemptions), true);
ANALYZE;
