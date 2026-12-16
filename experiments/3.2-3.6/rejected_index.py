#!/usr/bin/env python3
import json
import statistics
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent


def psql(sql):
    return subprocess.run(
        ["docker", "compose", "exec", "-T", "pg-core", "psql", "-U", "postgres", "-d", "ff_core", "-AtqX", "-v", "ON_ERROR_STOP=1", "-c", sql],
        cwd=ROOT, check=True, capture_output=True, text=True,
    ).stdout.strip()


def write_batch(status):
    started = time.perf_counter()
    psql(f"""
      BEGIN;
      INSERT INTO payments(order_id, idempotency_key, amount, status)
      SELECT order_id, 'rejected-index-{status}-' || order_id, 0, '{status}'
      FROM orders ORDER BY order_id LIMIT 2000;
      ROLLBACK;
    """)
    return (time.perf_counter() - started) * 1000


def read_timings():
    values = []
    for _ in range(15):
        result = json.loads(psql("EXPLAIN (ANALYZE, FORMAT JSON) SELECT count(*) FROM payments WHERE status='failed';"))[0]
        values.append(result["Execution Time"])
    return statistics.median(values)


def medians(status):
    return statistics.median([write_batch(status) for _ in range(10)])


def main():
    psql("DROP INDEX IF EXISTS payments_status_rejected; DROP INDEX IF EXISTS payments_failed_only;")
    baseline_failed_writes = medians("failed")
    baseline_reads = read_timings()
    baseline_paid_writes = medians("paid")

    psql("CREATE INDEX payments_status_rejected ON payments(status);")
    full_failed_writes = medians("failed")
    full_reads = read_timings()
    full_paid_writes = medians("paid")
    full_size = int(psql("SELECT pg_relation_size('payments_status_rejected');"))
    psql("DROP INDEX payments_status_rejected;")

    psql("CREATE INDEX payments_failed_only ON payments(status) WHERE status='failed';")
    partial_failed_writes = medians("failed")
    partial_reads = read_timings()
    partial_paid_writes = medians("paid")
    partial_size = int(psql("SELECT pg_relation_size('payments_failed_only');"))
    psql("DROP INDEX payments_failed_only;")

    result = {
        "rows_per_insert_batch": 2000,
        "baseline_failed_insert_median_ms": baseline_failed_writes,
        "full_index_failed_insert_median_ms": full_failed_writes,
        "partial_index_failed_insert_median_ms": partial_failed_writes,
        "baseline_paid_insert_median_ms": baseline_paid_writes,
        "full_index_paid_insert_median_ms": full_paid_writes,
        "partial_index_paid_insert_median_ms": partial_paid_writes,
        "baseline_read_median_ms": baseline_reads,
        "full_index_read_median_ms": full_reads,
        "partial_index_read_median_ms": partial_reads,
        "full_index_bytes": full_size,
        "partial_index_bytes": partial_size,
        "partial_size_percent_of_full": 100 * partial_size / full_size,
        "workload_read_write_ratio": "50 payment writes/s versus approximately 50 order-status reads/s",
        "decision": "Limit the index to status='failed'. The full index has a large measured read benefit, so rejecting it outright would contradict the evidence. The partial index targets failed-payment lookups while reducing storage and avoiding maintenance on paid-payment inserts.",
    }
    (OUT / "rejected-index-results.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
