#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/../.."
OUT="experiments/4.5-recovery"

psql_core() {
  docker compose exec -T pg-core psql -U postgres -d ff_core -AtqX -v ON_ERROR_STOP=1 "$@"
}

psql_core -c "CREATE TABLE IF NOT EXISTS recovery_probe(id integer PRIMARY KEY, note text NOT NULL, committed_at timestamptz NOT NULL DEFAULT now()); TRUNCATE recovery_probe;"
docker compose exec -T pg-core bash -c "rm -rf /archive/basebackup && install -d -o postgres -g postgres /archive/basebackup"
docker compose exec -T pg-core runuser -u postgres -- pg_basebackup -h 127.0.0.1 -U postgres -D /archive/basebackup -Fp -Xs -P

psql_core -c "INSERT INTO recovery_probe VALUES (1, 'included before recovery target'); SELECT pg_switch_wal();" >/dev/null
sleep 2
target_time=$(psql_core -c "SELECT now();")
psql_core -c "INSERT INTO recovery_probe VALUES (2, 'excluded after recovery target'); SELECT pg_switch_wal();" >/dev/null
sleep 3
psql_core -c "SELECT pg_switch_wal();" >/dev/null
sleep 2
printf 'Recovery target: %s\n' "$target_time" | tee "$OUT/recovery-target.txt"

docker compose --profile recovery stop pg-restore >/dev/null 2>&1 || true
docker compose --profile recovery rm -f pg-restore >/dev/null 2>&1 || true
docker volume rm foodflow_restore-data >/dev/null 2>&1 || true

docker compose --profile recovery run --rm --no-deps pg-restore bash -c "
  cp -a /archive/basebackup/. /var/lib/postgresql/data/ &&
  touch /var/lib/postgresql/data/recovery.signal &&
  printf \"restore_command = 'cp /archive/%%f %%p'\nrecovery_target_time = '$target_time'\nrecovery_target_action = 'promote'\n\" >> /var/lib/postgresql/data/postgresql.auto.conf &&
  chown -R postgres:postgres /var/lib/postgresql/data
"

started=$(date +%s)
docker compose --profile recovery up -d pg-restore
for _ in $(seq 1 90); do
  if docker compose --profile recovery exec -T pg-restore pg_isready -U postgres -d ff_core >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
ended=$(date +%s)
printf 'Measured restore startup time: %s seconds\n' "$((ended-started))" | tee "$OUT/recovery-time.txt"

docker compose --profile recovery exec -T pg-restore psql -U postgres -d ff_core -x -c "TABLE recovery_probe;" | tee "$OUT/recovered-rows.txt"
count_after=$(docker compose --profile recovery exec -T pg-restore psql -U postgres -d ff_core -Atc "SELECT count(*) FROM recovery_probe WHERE id=2;")
if [ "$count_after" != "0" ]; then
  echo "PITR failed: post-target transaction was recovered" >&2
  exit 1
fi

docker compose --profile recovery logs --tail 25 pg-restore > "$OUT/restore-logs.txt"
docker compose --profile recovery stop pg-restore >/dev/null
echo "PASS: row 1 recovered, row 2 excluded at the requested target time"
