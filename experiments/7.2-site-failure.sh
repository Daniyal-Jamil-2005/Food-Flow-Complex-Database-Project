#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
trap 'docker start w-isb >/dev/null 2>&1 || true' EXIT
for _ in $(seq 1 90); do
  if curl -sf http://localhost:8080/health >/dev/null; then break; fi
  sleep 2
done

RATE=50 DURATION=15 CONCURRENCY=10 API_URL=http://localhost:8080 node api/load.js > experiments/7.2-site-failure-load.json &
load_pid=$!
sleep 5
docker stop w-isb >/dev/null
sleep 1
set +e
curl -sS -o experiments/7.2-site-failure-report.json -w '%{http_code}' http://localhost:8080/reports/sales > experiments/7.2-site-failure-report-status.txt
set -e
wait "$load_pid"
docker start w-isb >/dev/null
sleep 5
curl -sS http://localhost:8080/health | tee experiments/7.2-site-failure-recovery.json
cat experiments/7.2-site-failure-load.json
printf 'National report HTTP status during Islamabad failure: '
cat experiments/7.2-site-failure-report-status.txt
