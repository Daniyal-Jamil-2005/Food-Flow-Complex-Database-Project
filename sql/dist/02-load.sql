\set ON_ERROR_STOP on
\copy cities(city_id, code, name) FROM '/data/generated/cities.csv' WITH (FORMAT csv, HEADER true)
\copy restaurants(restaurant_id, city_id, name, address, active) FROM '/data/generated/restaurants.csv' WITH (FORMAT csv, HEADER true)
\copy customers(city_id, customer_id, name, phone, address, created_at) FROM '/data/generated/customers.csv' WITH (FORMAT csv, HEADER true)
\copy menu_items(city_id, item_id, restaurant_id, name, price, stock_qty, is_deal, version) FROM '/data/generated/menu_items.csv' WITH (FORMAT csv, HEADER true)
\copy delivery_riders(city_id, rider_id, name, phone, status) FROM '/data/generated/delivery_riders.csv' WITH (FORMAT csv, HEADER true)
\copy vouchers(voucher_id, code, description, discount_percent, max_redemptions, redeemed_count) FROM '/data/generated/vouchers.csv' WITH (FORMAT csv, HEADER true)
\copy orders(city_id, order_id, customer_id, restaurant_id, voucher_id, status, total_amount, created_at) FROM '/data/generated/orders.csv' WITH (FORMAT csv, HEADER true)
\copy order_items(city_id, order_id, item_id, quantity, unit_price) FROM '/data/generated/order_items.csv' WITH (FORMAT csv, HEADER true)
\copy payments(city_id, payment_id, order_id, idempotency_key, amount, status, created_at) FROM '/data/generated/payments.csv' WITH (FORMAT csv, HEADER true)
\copy deliveries(city_id, delivery_id, order_id, rider_id, status, status_rank, status_ts, updated_at) FROM '/data/generated/deliveries.csv' WITH (FORMAT csv, HEADER true)
\copy redemptions(city_id, redemption_id, voucher_id, order_id, customer_id, redeemed_at) FROM '/data/generated/redemptions.csv' WITH (FORMAT csv, HEADER true)

ANALYZE;
