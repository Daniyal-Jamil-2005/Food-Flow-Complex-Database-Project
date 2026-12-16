#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

cd "$(dirname "$0")/.."
psql_cmd=(docker compose exec -T coord-hq psql -U postgres -d ff_dist -AtX)

move_group() {
  local anchor_shard="$1"
  local target="$2"
  local shard_id source_node source_port

  while IFS='|' read -r shard_id source_node source_port; do
    [ -n "$shard_id" ] || continue
    if [ "$source_node" != "$target" ]; then
      echo "Moving shard $shard_id from $source_node to $target"
      "${psql_cmd[@]}" -c "SELECT citus_move_shard_placement($shard_id, '$source_node', $source_port, '$target', 5432);" >/dev/null
    fi
  done < <("${psql_cmd[@]}" -F '|' -c "
    SELECT cs.shardid, cs.nodename, cs.nodeport
    FROM pg_dist_shard anchor
    JOIN pg_dist_shard ds
      ON ds.shardminvalue = anchor.shardminvalue
     AND ds.shardmaxvalue = anchor.shardmaxvalue
    JOIN pg_dist_partition p ON p.logicalrelid = ds.logicalrelid
    JOIN citus_shards cs ON cs.shardid = ds.shardid
    WHERE anchor.shardid = $anchor_shard
      AND p.colocationid = (
        SELECT colocationid FROM pg_dist_partition WHERE logicalrelid = 'customers'::regclass
      )
    ORDER BY cs.shardid;
  ")
}

city_shards=$("${psql_cmd[@]}" -c "SELECT count(*) FROM pg_dist_shard WHERE logicalrelid = 'customers'::regclass;")
if [ "$city_shards" = "1" ]; then
  "${psql_cmd[@]}" -c "SELECT isolate_tenant_to_new_shard('customers', 1, cascade_option => 'CASCADE');" >/dev/null
  "${psql_cmd[@]}" -c "SELECT isolate_tenant_to_new_shard('customers', 2, cascade_option => 'CASCADE');" >/dev/null
elif [ "$city_shards" -lt 3 ]; then
  echo "Unexpected customers shard count: $city_shards" >&2
  exit 1
fi

"${psql_cmd[@]}" -c "
  INSERT INTO customers(city_id, customer_id, name, phone, address)
  VALUES (1,-1,'placement probe','',''), (2,-2,'placement probe','',''), (3,-3,'placement probe','','')
  ON CONFLICT (city_id, customer_id) DO NOTHING;
" >/dev/null

for city_id in 1 2 3; do
  case "$city_id" in
    1) target=w-lhr ;;
    2) target=w-khi ;;
    3) target=w-isb ;;
  esac
  anchor_shard=$("${psql_cmd[@]}" -c "
    SELECT shardid
    FROM run_command_on_shards('customers', 'SELECT string_agg(city_id::text, '','') FROM %s WHERE customer_id < 0;')
    WHERE result = '$city_id'
    LIMIT 1;
  ")
  if [ -z "$anchor_shard" ]; then
    echo "Could not locate city $city_id shard" >&2
    exit 1
  fi
  move_group "$anchor_shard" "$target"
done

"${psql_cmd[@]}" -c "DELETE FROM customers WHERE customer_id IN (-1,-2,-3);" >/dev/null

voucher_shard=$("${psql_cmd[@]}" -c "SELECT shardid FROM pg_dist_shard WHERE logicalrelid = 'vouchers'::regclass;")
while IFS='|' read -r shard_id source_node source_port; do
  [ -n "$shard_id" ] || continue
  if [ "$source_node" != "w-lhr" ]; then
    echo "Moving voucher colocation shard $shard_id to w-lhr"
    "${psql_cmd[@]}" -c "SELECT citus_move_shard_placement($shard_id, '$source_node', $source_port, 'w-lhr', 5432);" >/dev/null
  fi
done < <("${psql_cmd[@]}" -F '|' -c "
  SELECT cs.shardid, cs.nodename, cs.nodeport
  FROM pg_dist_shard anchor
  JOIN pg_dist_shard ds
    ON ds.shardminvalue = anchor.shardminvalue
   AND ds.shardmaxvalue = anchor.shardmaxvalue
  JOIN pg_dist_partition p ON p.logicalrelid = ds.logicalrelid
  JOIN citus_shards cs ON cs.shardid = ds.shardid
  WHERE anchor.shardid = $voucher_shard
    AND p.colocationid = (
      SELECT colocationid FROM pg_dist_partition WHERE logicalrelid = 'vouchers'::regclass
    )
  ORDER BY cs.shardid;
")

"${psql_cmd[@]}" -F '|' -c "
  SELECT cs.table_name, cs.shardid, cs.nodename, cs.nodeport
  FROM citus_shards cs
  JOIN pg_dist_partition p ON p.logicalrelid = cs.table_name
  WHERE p.partmethod = 'h'
  ORDER BY cs.table_name, cs.shardid, cs.nodename;
"
