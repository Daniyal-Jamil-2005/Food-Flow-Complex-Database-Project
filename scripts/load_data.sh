#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

cd "$(dirname "$0")/.."
mongo_uri="mongodb://mongo-lhr:27017,mongo-khi:27018,mongo-isb:27019/ff_events?replicaSet=rs0"

core_count=$(docker compose exec -T pg-core psql -U postgres -d ff_core -Atc "SELECT count(*) FROM orders;")
if [ "$core_count" = "0" ]; then
  echo "Loading ff_core"
  docker compose exec -T pg-core psql -U postgres -d ff_core -f /sql/core/03-load.sql
else
  echo "ff_core already contains $core_count orders; skipping"
fi

dist_count=$(docker compose exec -T coord-hq psql -U postgres -d ff_dist -Atc "SELECT count(*) FROM orders;")
if [ "$dist_count" = "0" ]; then
  echo "Loading ff_dist"
  docker compose exec -T coord-hq psql -U postgres -d ff_dist -f /sql/dist/02-load.sql
else
  echo "ff_dist already contains $dist_count orders; skipping"
fi
docker compose exec -T coord-hq psql -U postgres -d ff_dist -c "ANALYZE;" >/dev/null

mongo_count=$(docker compose exec -T mongo-lhr mongosh "$mongo_uri" --quiet --eval 'db.getSiblingDB("ff_events").tracking_events.countDocuments({})')
if [ "$mongo_count" = "0" ]; then
  echo "Loading MongoDB tracking events and reviews"
  docker compose exec -T mongo-lhr mongoimport \
    --uri "$mongo_uri" \
    --collection tracking_events \
    --file /data/generated/tracking_events.jsonl \
    --numInsertionWorkers 4
  docker compose exec -T mongo-lhr mongoimport \
    --uri "$mongo_uri" \
    --collection reviews \
    --file /data/generated/reviews.jsonl \
    --numInsertionWorkers 4
else
  echo "MongoDB already contains $mongo_count tracking events; skipping"
fi
