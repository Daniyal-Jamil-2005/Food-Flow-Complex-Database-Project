#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1

cd "$(dirname "$0")/../.."

docker compose exec -T w-lhr psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 \
  -c "CREATE TABLE IF NOT EXISTS replication_probe(id integer PRIMARY KEY, written_at timestamptz NOT NULL);"

primary_value=$(docker compose exec -T w-lhr psql -U postgres -d ff_dist -Atqc \
  "INSERT INTO replication_probe VALUES (1, now()) ON CONFLICT (id) DO UPDATE SET written_at = now() RETURNING written_at;")

for _ in $(seq 1 60); do
  standby_value=$(docker compose exec -T w-lhr-sb psql -U postgres -d ff_dist -Atqc \
    "SELECT written_at FROM replication_probe WHERE id = 1;" 2>/dev/null || true)
  if [ "$standby_value" = "$primary_value" ]; then
    break
  fi
  sleep 1
done

if [ "$standby_value" != "$primary_value" ]; then
  echo "Standby did not replay the probe write" >&2
  exit 1
fi

echo "Primary value: $primary_value"
echo "Standby value: $standby_value"

docker compose exec -T w-lhr psql -U postgres -d ff_dist -x -c \
  "SELECT application_name, state, sync_state, write_lag, flush_lag, replay_lag FROM pg_stat_replication;"
docker compose exec -T w-lhr-sb psql -U postgres -d ff_dist -x -c \
  "SELECT pg_is_in_recovery() AS is_standby, pg_last_wal_replay_lsn() AS replay_lsn, now() - pg_last_xact_replay_timestamp() AS observed_replay_delay;"
