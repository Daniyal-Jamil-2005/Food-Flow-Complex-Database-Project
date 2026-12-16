\set ON_ERROR_STOP on
SELECT 'orders_city_created' AS index_name, root, level, fastroot, fastlevel
FROM bt_metap('orders_city_created')
UNION ALL
SELECT 'order_items_order', root, level, fastroot, fastlevel FROM bt_metap('order_items_order')
UNION ALL
SELECT 'orders_restaurant_created', root, level, fastroot, fastlevel FROM bt_metap('orders_restaurant_created');

SELECT 'orders_city_created' AS index_name, blkno, type, btpo_level, live_items, avg_item_size, page_size, free_size
FROM bt_multi_page_stats('orders_city_created', 1, -1)
WHERE btpo_level > 0
ORDER BY btpo_level DESC, blkno;

SELECT itemoffset, ctid, itemlen
FROM bt_page_items('orders_city_created', (SELECT root FROM bt_metap('orders_city_created')))
ORDER BY itemoffset;

SELECT indexrelname AS index_name, idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes
WHERE relname = 'orders'
ORDER BY indexrelname;

EXPLAIN (ANALYZE, BUFFERS)
SELECT customer_id, phone FROM customers WHERE phone = (SELECT phone FROM customers LIMIT 1);
