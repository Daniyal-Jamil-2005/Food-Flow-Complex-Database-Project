#!/usr/bin/env python3
import json
import statistics
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent
RUNS = 30
WARMUPS = 3


def psql(sql):
    result = subprocess.run(
        ["docker", "compose", "exec", "-T", "pg-core", "psql", "-U", "postgres", "-d", "ff_core", "-AtqX", "-v", "ON_ERROR_STOP=1", "-c", sql],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


def explain(query):
    raw = psql(f"EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) {query}")
    return json.loads(raw)[0]


def benchmark(label, query):
    for _ in range(WARMUPS):
        explain(query)
    timings = []
    last_plan = None
    for _ in range(RUNS):
        last_plan = explain(query)
        timings.append(last_plan["Execution Time"])
    sorted_times = sorted(timings)
    p95_index = max(0, int(0.95 * (len(sorted_times) - 1)))
    result = {
        "median_ms": statistics.median(timings),
        "p95_ms": sorted_times[p95_index],
        "min_ms": min(timings),
        "max_ms": max(timings),
        "runs": timings,
    }
    (OUT / f"{label}.plan.json").write_text(json.dumps(last_plan, indent=2), encoding="utf-8")
    print(f"{label}: median={result['median_ms']:.3f} ms, p95={result['p95_ms']:.3f} ms", flush=True)
    return result


queries = {
    "q1_join": """
      SELECT c.name AS city, r.name AS restaurant, o.order_id,
             d.status_ts - o.created_at AS delivery_time
      FROM orders o
      JOIN customers cu ON cu.customer_id = o.customer_id
      JOIN restaurants r ON r.restaurant_id = o.restaurant_id
      JOIN cities c ON c.city_id = o.city_id
      JOIN deliveries d ON d.order_id = o.order_id
      WHERE o.city_id = 1 AND o.status = 'delivered'
      ORDER BY o.order_id LIMIT 100
    """,
    "q2_aggregation": """
      SELECT c.name AS city, r.restaurant_id, r.name AS restaurant,
             count(*) AS orders, sum(o.total_amount) AS sales
      FROM orders o
      JOIN cities c ON c.city_id = o.city_id
      JOIN restaurants r ON r.restaurant_id = o.restaurant_id
      WHERE o.status IN ('paid', 'delivered')
      GROUP BY c.name, r.restaurant_id, r.name
      ORDER BY sales DESC
    """,
    "q3_correlated": """
      SELECT cu.customer_id, cu.name, latest.total_amount
      FROM customers cu
      JOIN orders latest ON latest.customer_id = cu.customer_id
      WHERE cu.customer_id <= 10
      AND latest.created_at = (
        SELECT max(o.created_at) FROM orders o WHERE o.customer_id = cu.customer_id
      )
      AND latest.total_amount > (
        SELECT avg(o.total_amount) FROM orders o WHERE o.customer_id = cu.customer_id
      )
      LIMIT 25
    """,
    "q4_top_n": """
      SELECT city, restaurant, sales, sales_rank
      FROM (
        SELECT c.name AS city, r.name AS restaurant, sum(o.total_amount) AS sales,
               row_number() OVER (PARTITION BY c.city_id ORDER BY sum(o.total_amount) DESC) AS sales_rank
        FROM orders o
        JOIN cities c ON c.city_id = o.city_id
        JOIN restaurants r ON r.restaurant_id = o.restaurant_id
        WHERE o.status IN ('paid', 'delivered')
        GROUP BY c.city_id, c.name, r.name
      ) ranked
      WHERE sales_rank <= 3
      ORDER BY city, sales_rank
    """,
    "q5_range": """
      SELECT order_id, created_at, total_amount
      FROM orders
      WHERE city_id = 1
        AND created_at BETWEEN '2026-11-03 12:00:00+00' AND '2026-11-10 12:00:00+00'
      ORDER BY created_at
      LIMIT 100
    """,
}

rewrites = {
    "q1_join": """
      WITH city_orders AS (
        SELECT o.order_id, o.customer_id, o.restaurant_id, o.created_at, d.status_ts
        FROM orders o JOIN deliveries d USING (order_id)
        WHERE o.city_id = 1 AND o.status = 'delivered'
      )
      SELECT c.name AS city, r.name AS restaurant, o.order_id,
             o.status_ts - o.created_at AS delivery_time
      FROM city_orders o
      JOIN customers cu ON cu.customer_id = o.customer_id
      JOIN restaurants r ON r.restaurant_id = o.restaurant_id
      JOIN cities c ON c.city_id = 1
      ORDER BY o.order_id LIMIT 100
    """,
    "q3_correlated": """
      WITH averages AS (
        SELECT customer_id, avg(total_amount) AS average_total
        FROM orders GROUP BY customer_id
      ), latest AS (
        SELECT customer_id, total_amount, created_at,
               row_number() OVER (PARTITION BY customer_id ORDER BY created_at DESC) AS rn
        FROM orders
      )
      SELECT cu.customer_id, cu.name, latest.total_amount
      FROM latest
      JOIN customers cu ON cu.customer_id = latest.customer_id
      JOIN averages a ON a.customer_id = latest.customer_id
      WHERE latest.rn = 1 AND latest.total_amount > a.average_total
        AND cu.customer_id <= 10
      LIMIT 25
    """,
    "q4_top_n": """
      SELECT c.name AS city, top_restaurants.*
      FROM cities c
      JOIN LATERAL (
        SELECT r.name AS restaurant, sum(o.total_amount) AS sales
        FROM orders o
        JOIN restaurants r ON r.restaurant_id = o.restaurant_id
        WHERE o.city_id = c.city_id AND o.status IN ('paid', 'delivered')
        GROUP BY r.name
        ORDER BY sales DESC
        LIMIT 3
      ) top_restaurants ON true
      ORDER BY c.city_id, top_restaurants.sales DESC
    """,
    "q5_range": """
      SELECT order_id, created_at, total_amount
      FROM orders
      WHERE city_id = 1
        AND created_at >= '2026-11-03 12:00:00+00'
        AND created_at < '2026-11-10 12:00:00.000001+00'
      ORDER BY created_at
      LIMIT 100
    """,
}


def main():
    started = time.time()
    results = {}
    for name, query in queries.items():
        results[name] = {"baseline": benchmark(f"{name}.baseline", query)}

    psql("""
      DROP MATERIALIZED VIEW IF EXISTS mv_city_sales;
      CREATE MATERIALIZED VIEW mv_city_sales AS
      SELECT c.name AS city, r.restaurant_id, r.name AS restaurant,
             count(*) AS orders, sum(o.total_amount) AS sales
      FROM orders o
      JOIN cities c ON c.city_id = o.city_id
      JOIN restaurants r ON r.restaurant_id = o.restaurant_id
      WHERE o.status IN ('paid', 'delivered')
      GROUP BY c.name, r.restaurant_id, r.name;
    """)
    results["q2_aggregation"]["non_index"] = benchmark(
        "q2_aggregation.non_index_materialized_view",
        "SELECT * FROM mv_city_sales ORDER BY sales DESC",
    )
    for name, query in rewrites.items():
        results[name]["non_index"] = benchmark(f"{name}.non_index_rewrite", query)

    psql((OUT / "indexes.sql").read_text(encoding="utf-8").replace("\\set ON_ERROR_STOP on", ""))
    for name, query in queries.items():
        results[name]["btree_indexes"] = benchmark(f"{name}.btree_indexes", query)

    summary = {
        "runs_per_strategy": RUNS,
        "warmups_per_strategy": WARMUPS,
        "results": results,
        "elapsed_seconds": time.time() - started,
    }
    (OUT / "benchmark-results.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(f"Benchmarks completed in {summary['elapsed_seconds']:.1f} seconds")


if __name__ == "__main__":
    main()
