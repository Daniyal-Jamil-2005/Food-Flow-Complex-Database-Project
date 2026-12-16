#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

cd "$(dirname "$0")/.."
schema_only="${1:-}"
mongo_uri="mongodb://mongo-lhr:27017,mongo-khi:27018,mongo-isb:27019/ff_events?replicaSet=rs0"

assert_count() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [ "$actual" != "$expected" ]; then
    echo "FAIL: $label expected $expected, found $actual" >&2
    exit 1
  fi
  echo "PASS: $label = $actual"
}

if [ "$schema_only" != "--schema-only" ]; then
  for database in core dist; do
    if [ "$database" = "core" ]; then
      container=pg-core
      db=ff_core
    else
      container=coord-hq
      db=ff_dist
    fi
    while IFS='|' read -r table actual; do
      case "$table" in
        customers) expected=50000 ;;
        restaurants) expected=1500 ;;
        menu_items) expected=30000 ;;
        delivery_riders) expected=3000 ;;
        orders) expected=150000 ;;
        order_items) expected=375000 ;;
        payments) expected=165000 ;;
        deliveries) expected=140000 ;;
        vouchers) expected=100 ;;
        redemptions) expected=30000 ;;
        *) echo "Unknown table $table" >&2; exit 1 ;;
      esac
      assert_count "$db.$table" "$expected" "$actual"
    done < <(docker compose exec -T "$container" psql -U postgres -d "$db" -AtF '|' -c "
      SELECT 'customers', count(*) FROM customers
      UNION ALL SELECT 'restaurants', count(*) FROM restaurants
      UNION ALL SELECT 'menu_items', count(*) FROM menu_items
      UNION ALL SELECT 'delivery_riders', count(*) FROM delivery_riders
      UNION ALL SELECT 'orders', count(*) FROM orders
      UNION ALL SELECT 'order_items', count(*) FROM order_items
      UNION ALL SELECT 'payments', count(*) FROM payments
      UNION ALL SELECT 'deliveries', count(*) FROM deliveries
      UNION ALL SELECT 'vouchers', count(*) FROM vouchers
      UNION ALL SELECT 'redemptions', count(*) FROM redemptions;
    ")
  done

  skew=$(docker compose exec -T pg-core psql -U postgres -d ff_core -Atc "
    WITH restaurant_orders AS (
      SELECT restaurant_id, count(*) AS order_count FROM orders GROUP BY restaurant_id
    ), ranked AS (
      SELECT order_count, row_number() OVER (ORDER BY order_count DESC, restaurant_id) AS rn
      FROM restaurant_orders
    )
    SELECT round(100.0 * sum(order_count) FILTER (WHERE rn <= 15) / sum(order_count), 2) FROM ranked;
  ")
  assert_count "Top 1% restaurant order share (%)" "40.00" "$skew"

  mongo_counts=$(docker compose exec -T mongo-lhr mongosh "$mongo_uri" --quiet --eval 'db.getSiblingDB("ff_events").tracking_events.countDocuments({}) + "|" + db.getSiblingDB("ff_events").reviews.countDocuments({})')
  IFS='|' read -r tracking_count review_count <<< "$mongo_counts"
  assert_count "MongoDB tracking_events" 600000 "$tracking_count"
  assert_count "MongoDB reviews" 45000 "$review_count"
fi

shard_count=$(docker compose exec -T coord-hq psql -U postgres -d ff_dist -Atc "SELECT count(*) FROM pg_dist_shard;")
assert_count "Citus shards including vertical fragments, empty isolation ranges and reference tables" 59 "$shard_count"

while IFS='|' read -r node actual; do
  case "$node" in
    w-lhr) expected=13 ;;
    w-khi) expected=11 ;;
    w-isb) expected=33 ;;
    *) echo "Unexpected Citus node $node" >&2; exit 1 ;;
  esac
  assert_count "Citus hash placements on $node" "$expected" "$actual"
done < <(docker compose exec -T coord-hq psql -U postgres -d ff_dist -AtF '|' -c "
  SELECT cs.nodename, count(*)
  FROM citus_shards cs
  JOIN pg_dist_partition p ON p.logicalrelid = cs.table_name
  WHERE p.partmethod = 'h'
  GROUP BY cs.nodename
  ORDER BY cs.nodename;
")

replica_count=$(docker compose exec -T w-lhr psql -U postgres -d ff_dist -Atc "SELECT count(*) FROM pg_stat_replication WHERE state = 'streaming';")
assert_count "Lahore streaming standby" 1 "$replica_count"

mongo_members=$(docker compose exec -T mongo-lhr mongosh --quiet --eval 'rs.status().members.length')
assert_count "MongoDB replica-set members" 3 "$mongo_members"
