#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/../.."
OUT="experiments/4.4-deadlock"

psql_cmd() {
  docker compose exec -T pg-core psql -U postgres -d ff_core -v ON_ERROR_STOP=1 "$@"
}

psql_cmd -c "DROP TABLE IF EXISTS deadlock_probe; CREATE TABLE deadlock_probe(id integer PRIMARY KEY, value integer NOT NULL); INSERT INTO deadlock_probe VALUES (1,0),(2,0);"

set +e
psql_cmd -c "BEGIN; UPDATE deadlock_probe SET value=1 WHERE id=1; SELECT pg_sleep(2); UPDATE deadlock_probe SET value=1 WHERE id=2; COMMIT;" >"$OUT/deadlock-t1.txt" 2>&1 &
pid1=$!
sleep 1
psql_cmd -c "BEGIN; UPDATE deadlock_probe SET value=2 WHERE id=2; SELECT pg_sleep(2); UPDATE deadlock_probe SET value=2 WHERE id=1; COMMIT;" >"$OUT/deadlock-t2.txt" 2>&1 &
pid2=$!
sleep 1
psql_cmd -c "SELECT pid, pg_blocking_pids(pid) AS blocking_pids, query FROM pg_stat_activity WHERE datname='ff_core' AND cardinality(pg_blocking_pids(pid)) > 0;" >"$OUT/wait-for-graph.txt" 2>&1
wait "$pid1"
wait "$pid2"
set -e

cat "$OUT/deadlock-t1.txt" "$OUT/deadlock-t2.txt" "$OUT/wait-for-graph.txt"
if ! grep -q "deadlock detected" "$OUT/deadlock-t1.txt" "$OUT/deadlock-t2.txt"; then
  echo "Expected a PostgreSQL deadlock detection message" >&2
  exit 1
fi

echo "=== Consistent lock ordering prevention ==="
psql_cmd -c "BEGIN; UPDATE deadlock_probe SET value=10 WHERE id=1; SELECT pg_sleep(1); UPDATE deadlock_probe SET value=10 WHERE id=2; COMMIT;" >"$OUT/ordered-t1.txt" 2>&1 &
pid1=$!
psql_cmd -c "BEGIN; UPDATE deadlock_probe SET value=20 WHERE id=1; SELECT pg_sleep(1); UPDATE deadlock_probe SET value=20 WHERE id=2; COMMIT;" >"$OUT/ordered-t2.txt" 2>&1 &
pid2=$!
wait "$pid1"; wait "$pid2"
cat "$OUT/ordered-t1.txt" "$OUT/ordered-t2.txt"
psql_cmd -c "TABLE deadlock_probe;"
