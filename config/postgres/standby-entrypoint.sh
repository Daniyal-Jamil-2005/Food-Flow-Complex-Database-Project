#!/usr/bin/env bash
set -euo pipefail

PGDATA="${PGDATA:-/var/lib/postgresql/data}"

if [ ! -s "$PGDATA/PG_VERSION" ]; then
  chown -R postgres:postgres "$PGDATA"
  until pg_isready -h w-lhr -p 5432 -U postgres -d ff_dist; do
    sleep 2
  done

  runuser -u postgres -- pg_basebackup \
    -d "host=w-lhr port=5432 user=postgres password=${POSTGRES_PASSWORD}" \
    -D "$PGDATA" \
    -Fp -Xs -P -R \
    -C -S w_lhr_sb
fi

exec docker-entrypoint.sh postgres \
  -c wal_level=logical \
  -c hot_standby=on \
  -c max_wal_senders=10 \
  -c max_replication_slots=10 \
  -c shared_buffers=128MB \
  -c max_connections=200
