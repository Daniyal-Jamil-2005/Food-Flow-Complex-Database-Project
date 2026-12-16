#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."

required=(
  README.md docker-compose.yml data/gen_data.py data/generated/manifest.json
  sql/core/00-schema.sql sql/core/01-objects.sql sql/core/02-advanced-queries.sql
  sql/dist/01-schema.sql sql/dist/04-vertical-fragments.sql
  experiments/3.2-3.6/benchmark-results.json
  experiments/3.3-statistics/output.txt
  experiments/3.2-3.6/fanout-output.txt
  experiments/3.2-3.6/rejected-index-results.json
  experiments/4.2-schedules/schedules.md
  experiments/4.3-concurrency/output.txt
  experiments/4.4-deadlock/output.txt
  experiments/4.5-recovery/recovered-rows.txt
  experiments/5.1-fragmentation/output.txt
  experiments/5.3-distributed-query/output.txt
  experiments/5.4-distributed-commit/output.txt
  experiments/5.6-availability/failover-result.txt
  experiments/6.1-nosql/output.txt
  experiments/6.2-deployment/comparison.md
  experiments/7.1-end-to-end-output.json
  experiments/7.2-load-3x-final.json
  experiments/7.2-site-failure-load.json
  report/FoodFlow_Report.md report/Evidence_Appendix.md
  report/Assumptions-and-Lessons.md report/Viva_Guide.md report/Requirement_Audit.md
)
for file in "${required[@]}"; do
  if [ ! -s "$file" ]; then
    echo "MISSING: $file" >&2
    exit 1
  fi
done
echo "PASS: all required implementation and evidence artifacts exist"

for file in scripts/*.sh experiments/*/*.sh config/postgres/*.sh config/postgres/initdb/*.sh; do
  bash -n "$file"
done
node --check api/server.js
node --check api/load.js
node --check report/build.js
python -c "import ast,pathlib; [ast.parse(p.read_text(encoding='utf-8')) for p in pathlib.Path('.').glob('**/*.py') if 'node_modules' not in p.parts]"
docker compose config --quiet
echo "PASS: shell, JavaScript, Python and Compose syntax"

bash scripts/verify.sh
bash scripts/smoke_tests.sh

for _ in $(seq 1 90); do
  if curl -sf http://localhost:8080/health; then break; fi
  sleep 2
done
curl -sf http://localhost:8080/health >/dev/null
echo "PASS: API and tracking dependencies are healthy"

npm --prefix report run build
npm --prefix report run build -- Evidence_Appendix.md Evidence_Appendix.pdf
npm --prefix report run build -- Requirement_Audit.md Requirement_Audit.pdf
echo "PASS: final assignment audit completed"
