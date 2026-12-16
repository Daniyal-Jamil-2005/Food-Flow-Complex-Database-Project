#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
wait_api() {
  for _ in $(seq 1 90); do
    if curl -sf http://localhost:8080/health >/dev/null; then return 0; fi
    sleep 2
  done
  return 1
}

PG_ISOLATION="read committed" docker compose up -d --force-recreate api >/dev/null
wait_api
RATE=50 DURATION=10 CONCURRENCY=5 API_URL=http://localhost:8080 node api/load.js | tee experiments/7.2-isolation-read-committed.json

PG_ISOLATION="serializable" docker compose up -d --force-recreate api >/dev/null
sleep 5
set +e
RATE=50 DURATION=10 CONCURRENCY=5 API_URL=http://localhost:8080 node api/load.js | tee experiments/7.2-isolation-serializable.json
set -e

PG_ISOLATION="read committed" docker compose up -d --force-recreate api >/dev/null
sleep 5
