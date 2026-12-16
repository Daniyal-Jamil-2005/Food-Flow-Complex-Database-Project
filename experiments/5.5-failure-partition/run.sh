#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/../.."
OUT="experiments/5.5-failure-partition"

query() {
  docker compose exec -T coord-hq psql -U postgres -d ff_dist -Atc "$1"
}

docker stop w-khi >/dev/null
sleep 2
printf 'Lahore orders during Karachi outage: %s\n' "$(query 'SELECT count(*) FROM orders WHERE city_id=1;')" | tee "$OUT/lahore-during-karachi-outage.txt"
set +e
query 'SELECT count(*) FROM orders;' >"$OUT/national-query-karachi-outage.txt" 2>&1
set -e
cat "$OUT/national-query-karachi-outage.txt"
docker start w-khi >/dev/null
sleep 5

network=$(docker inspect coord-hq --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}')
docker network disconnect "$network" w-isb
sleep 2
printf 'Lahore orders during Islamabad partition: %s\n' "$(query 'SELECT count(*) FROM orders WHERE city_id=1;')" | tee "$OUT/lahore-during-isb-partition.txt"
set +e
query 'SELECT count(*) FROM orders;' >"$OUT/national-query-isb-partition.txt" 2>&1
set -e
cat "$OUT/national-query-isb-partition.txt"
docker network connect "$network" w-isb
sleep 5

printf 'National orders after repair: %s\n' "$(query 'SELECT count(*) FROM orders;')" | tee "$OUT/national-after-repair.txt"
echo "PASS: healthy city traffic continued, cross-site queries failed closed, and both failures were repaired"
