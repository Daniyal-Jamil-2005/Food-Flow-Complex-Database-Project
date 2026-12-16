\set ON_ERROR_STOP on
SET citus.use_citus_managed_tables = false;

CREATE TABLE IF NOT EXISTS customer_core (
  city_id smallint NOT NULL,
  customer_id bigint NOT NULL,
  name text NOT NULL,
  created_at timestamptz NOT NULL,
  PRIMARY KEY (city_id, customer_id)
);

CREATE TABLE IF NOT EXISTS customer_contact (
  city_id smallint NOT NULL,
  customer_id bigint NOT NULL,
  phone text NOT NULL,
  address text NOT NULL,
  PRIMARY KEY (city_id, customer_id)
);

CREATE TABLE IF NOT EXISTS menu_catalog (
  city_id smallint NOT NULL,
  item_id bigint NOT NULL,
  restaurant_id bigint NOT NULL,
  name text NOT NULL,
  price numeric(12,2) NOT NULL,
  is_deal boolean NOT NULL,
  PRIMARY KEY (city_id, item_id)
);

CREATE TABLE IF NOT EXISTS menu_stock (
  city_id smallint NOT NULL,
  item_id bigint NOT NULL,
  stock_qty integer NOT NULL CHECK (stock_qty >= 0),
  version bigint NOT NULL,
  PRIMARY KEY (city_id, item_id)
);

SELECT create_distributed_table('customer_core', 'city_id', colocate_with => 'customers')
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_partition WHERE logicalrelid = 'customer_core'::regclass);
SELECT create_distributed_table('customer_contact', 'city_id', colocate_with => 'customers')
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_partition WHERE logicalrelid = 'customer_contact'::regclass);
SELECT create_distributed_table('menu_catalog', 'city_id', colocate_with => 'customers')
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_partition WHERE logicalrelid = 'menu_catalog'::regclass);
SELECT create_distributed_table('menu_stock', 'city_id', colocate_with => 'customers')
WHERE NOT EXISTS (SELECT 1 FROM pg_dist_partition WHERE logicalrelid = 'menu_stock'::regclass);

INSERT INTO customer_core
SELECT city_id, customer_id, name, created_at FROM customers
ON CONFLICT (city_id, customer_id) DO NOTHING;
INSERT INTO customer_contact
SELECT city_id, customer_id, phone, address FROM customers
ON CONFLICT (city_id, customer_id) DO NOTHING;
INSERT INTO menu_catalog
SELECT city_id, item_id, restaurant_id, name, price, is_deal FROM menu_items
ON CONFLICT (city_id, item_id) DO NOTHING;
INSERT INTO menu_stock
SELECT city_id, item_id, stock_qty, version FROM menu_items
ON CONFLICT (city_id, item_id) DO NOTHING;

ANALYZE customer_core;
ANALYZE customer_contact;
ANALYZE menu_catalog;
ANALYZE menu_stock;
