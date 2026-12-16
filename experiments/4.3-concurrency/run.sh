#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/../.."
OUT="experiments/4.3-concurrency"

psql_cmd() {
  docker compose exec -T pg-core psql -U postgres -d ff_core -v ON_ERROR_STOP=1 "$@"
}

psql_cmd -c "DROP TABLE IF EXISTS concurrency_probe; CREATE TABLE concurrency_probe(id integer PRIMARY KEY, value integer NOT NULL); INSERT INTO concurrency_probe VALUES (1,0),(2,0),(3,0);"

echo "=== Lost update at READ COMMITTED ==="
psql_cmd -c "BEGIN ISOLATION LEVEL READ COMMITTED; SELECT value FROM concurrency_probe WHERE id=1; SELECT pg_sleep(2); UPDATE concurrency_probe SET value=1 WHERE id=1; COMMIT;" >"$OUT/lost-update-t1.txt" 2>&1 &
pid1=$!
psql_cmd -c "BEGIN ISOLATION LEVEL READ COMMITTED; SELECT value FROM concurrency_probe WHERE id=1; SELECT pg_sleep(2); UPDATE concurrency_probe SET value=1 WHERE id=1; COMMIT;" >"$OUT/lost-update-t2.txt" 2>&1 &
pid2=$!
wait "$pid1"; wait "$pid2"
cat "$OUT/lost-update-t1.txt" "$OUT/lost-update-t2.txt"
psql_cmd -c "SELECT value AS lost_update_final_value FROM concurrency_probe WHERE id=1;"

echo "=== Atomic update prevention ==="
psql_cmd -c "UPDATE concurrency_probe SET value=0 WHERE id=1;"
psql_cmd -c "UPDATE concurrency_probe SET value=value+1 WHERE id=1; SELECT pg_sleep(1);" >/dev/null &
pid1=$!
psql_cmd -c "UPDATE concurrency_probe SET value=value+1 WHERE id=1;" >/dev/null &
pid2=$!
wait "$pid1"; wait "$pid2"
psql_cmd -c "SELECT value AS atomic_update_final_value FROM concurrency_probe WHERE id=1;"

echo "=== Dirty read is not visible ==="
psql_cmd -c "UPDATE concurrency_probe SET value=0 WHERE id=1;"
psql_cmd -c "BEGIN; UPDATE concurrency_probe SET value=99 WHERE id=1; SELECT pg_sleep(3); ROLLBACK;" >"$OUT/dirty-read-t1.txt" 2>&1 &
pid1=$!
sleep 1
psql_cmd -c "BEGIN ISOLATION LEVEL READ UNCOMMITTED; SELECT value AS value_seen_by_second_session FROM concurrency_probe WHERE id=1; COMMIT;"
wait "$pid1"

echo "=== Non-repeatable read at READ COMMITTED ==="
psql_cmd -c "UPDATE concurrency_probe SET value=0 WHERE id=1;"
psql_cmd -c "BEGIN ISOLATION LEVEL READ COMMITTED; SELECT value AS first_read FROM concurrency_probe WHERE id=1; SELECT pg_sleep(3); SELECT value AS second_read FROM concurrency_probe WHERE id=1; COMMIT;" >"$OUT/nonrepeatable-t1.txt" 2>&1 &
pid1=$!
sleep 1
psql_cmd -c "UPDATE concurrency_probe SET value=7 WHERE id=1;"
wait "$pid1"
cat "$OUT/nonrepeatable-t1.txt"

echo "=== Phantom at READ COMMITTED ==="
psql_cmd -c "DELETE FROM concurrency_probe WHERE id=2;"
psql_cmd -c "BEGIN ISOLATION LEVEL READ COMMITTED; SELECT count(*) AS first_count FROM concurrency_probe WHERE id BETWEEN 1 AND 3; SELECT pg_sleep(3); SELECT count(*) AS second_count FROM concurrency_probe WHERE id BETWEEN 1 AND 3; COMMIT;" >"$OUT/phantom-read-committed.txt" 2>&1 &
pid1=$!
sleep 1
psql_cmd -c "INSERT INTO concurrency_probe VALUES (2,5);"
wait "$pid1"
cat "$OUT/phantom-read-committed.txt"

echo "=== Phantom prevented at REPEATABLE READ ==="
psql_cmd -c "DELETE FROM concurrency_probe WHERE id=2;"
psql_cmd -c "BEGIN ISOLATION LEVEL REPEATABLE READ; SELECT count(*) AS first_count FROM concurrency_probe WHERE id BETWEEN 1 AND 3; SELECT pg_sleep(3); SELECT count(*) AS second_count FROM concurrency_probe WHERE id BETWEEN 1 AND 3; COMMIT;" >"$OUT/phantom-repeatable-read.txt" 2>&1 &
pid1=$!
sleep 1
psql_cmd -c "INSERT INTO concurrency_probe VALUES (2,5);"
wait "$pid1"
cat "$OUT/phantom-repeatable-read.txt"
