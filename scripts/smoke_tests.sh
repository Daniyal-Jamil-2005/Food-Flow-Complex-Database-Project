#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

cd "$(dirname "$0")/.."
mongo_uri="mongodb://mongo-lhr:27017,mongo-khi:27018,mongo-isb:27019/ff_events?replicaSet=rs0"

docker compose exec -T pg-core psql -U postgres -d ff_core -f /sql/core/04-smoke-tests.sql
docker compose exec -T coord-hq psql -U postgres -d ff_dist -f /sql/dist/03-smoke-tests.sql
docker compose exec -T mongo-lhr mongosh "$mongo_uri" --quiet --file /config/mongo/smoke.js
