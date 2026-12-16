SELECT count(*) AS rows_in_window,
       round(avg(pg_column_size(o))) AS average_order_row_bytes,
       sum(pg_column_size(o)) AS order_payload_bytes
FROM orders o
WHERE o.created_at >= '2026-11-02 12:00:00+00'
  AND o.created_at < '2026-11-03 12:00:00+00';

SELECT count(*) AS restaurant_rows,
       sum(pg_column_size(r)) AS restaurant_payload_bytes
FROM restaurants r;

SELECT shardid, result AS shard_total_bytes
FROM run_command_on_shards('orders', 'SELECT pg_total_relation_size(''%s'')::text;')
ORDER BY shardid;
