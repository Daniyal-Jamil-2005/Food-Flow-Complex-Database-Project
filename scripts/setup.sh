#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

cd "$(dirname "$0")/.."

skip_generate=false
skip_load=false
for argument in "$@"; do
  case "$argument" in
    --skip-generate) skip_generate=true ;;
    --skip-load) skip_load=true ;;
    *) echo "Usage: bash scripts/setup.sh [--skip-generate] [--skip-load]" >&2; exit 2 ;;
  esac
done

if [ "$skip_generate" = false ] || [ ! -f data/generated/manifest.json ]; then
  python data/gen_data.py
fi

docker compose up -d

docker compose exec -T pg-core chown postgres:postgres /archive

docker compose exec -T w-lhr bash -c 'rule="host replication postgres all scram-sha-256"; grep -qxF "$rule" /var/lib/postgresql/data/pg_hba.conf || echo "$rule" >> /var/lib/postgresql/data/pg_hba.conf'
docker compose exec -T w-lhr psql -U postgres -d ff_dist -c "SELECT pg_reload_conf();" >/dev/null

services=(pg-core coord-hq w-lhr w-khi w-isb w-lhr-sb mongo-lhr mongo-khi mongo-isb)
for service in "${services[@]}"; do
  echo "Waiting for $service"
  for _ in $(seq 1 90); do
    status=$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$service")
    if [ "$status" = "healthy" ]; then
      break
    fi
    if [ "$status" = "unhealthy" ] || [ "$status" = "exited" ] || [ "$status" = "dead" ]; then
      docker logs "$service" >&2
      exit 1
    fi
    sleep 2
  done
  if [ "$status" != "healthy" ]; then
    echo "$service did not become healthy" >&2
    exit 1
  fi
done

for worker in w-lhr w-khi w-isb; do
  docker compose exec -T "$worker" psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS citus;"
done

docker compose exec -T coord-hq psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 -f /sql/dist/00-cluster.sql
docker compose exec -T pg-core psql -U postgres -d ff_core -v ON_ERROR_STOP=1 -f /sql/core/00-schema.sql
docker compose exec -T pg-core psql -U postgres -d ff_core -v ON_ERROR_STOP=1 -f /sql/core/01-objects.sql
docker compose exec -T coord-hq psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 -f /sql/dist/01-schema.sql
bash scripts/place_shards.sh

for _ in $(seq 1 30); do
  replication_state=$(docker compose exec -T w-lhr psql -U postgres -d ff_dist -Atc "SELECT state FROM pg_stat_replication WHERE application_name = 'w-lhr-sb' OR client_addr IS NOT NULL LIMIT 1;")
  if [ "$replication_state" = "streaming" ]; then
    break
  fi
  sleep 2
done
if [ "$replication_state" = "streaming" ]; then
  docker compose exec -T w-lhr psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 \
    -c "ALTER SYSTEM SET synchronous_standby_names = '*';"
  docker compose exec -T w-lhr psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 \
    -c "SELECT pg_reload_conf();"
else
  echo "Lahore standby is not streaming" >&2
  exit 1
fi

mongo_uri="mongodb://mongo-lhr:27017,mongo-khi:27018,mongo-isb:27019/ff_events?replicaSet=rs0"
docker compose exec -T mongo-lhr mongosh --quiet --file /config/mongo/init-replica-set.js
for _ in $(seq 1 45); do
  primary=$(docker compose exec -T mongo-lhr mongosh --quiet --eval 'try { rs.status().members.filter(m => m.stateStr === "PRIMARY").map(m => m.name).join(",") } catch (e) { "" }')
  if [ -n "$primary" ]; then
    break
  fi
  sleep 2
done
if [ -z "$primary" ]; then
  echo "MongoDB did not elect a primary" >&2
  exit 1
fi
docker compose exec -T mongo-lhr mongosh "$mongo_uri" --quiet --file /config/mongo/setup.js

if [ "$skip_load" = false ]; then
  bash scripts/load_data.sh
fi
docker compose exec -T coord-hq psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 -f /sql/dist/04-vertical-fragments.sql >/dev/null

if [ "$skip_load" = true ]; then
  bash scripts/verify.sh --schema-only
else
  bash scripts/verify.sh
fi
