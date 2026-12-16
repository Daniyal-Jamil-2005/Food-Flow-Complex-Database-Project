\set ON_ERROR_STOP on
CREATE INDEX IF NOT EXISTS orders_city_created ON orders(city_id, created_at);
CREATE INDEX IF NOT EXISTS order_items_order ON order_items(order_id);
CREATE INDEX IF NOT EXISTS orders_restaurant_created ON orders(restaurant_id, created_at);
CREATE INDEX IF NOT EXISTS customers_phone_hash ON customers USING hash(phone);
CREATE EXTENSION IF NOT EXISTS pageinspect;
ANALYZE orders;
ANALYZE order_items;
ANALYZE customers;
