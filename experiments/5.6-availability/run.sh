#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/../.."
OUT="experiments/5.6-availability"
URI="mongodb://mongo-lhr:27017,mongo-khi:27018,mongo-isb:27019/ff_events?replicaSet=rs0"

primary=$(docker compose exec -T mongo-lhr mongosh --quiet --eval 'rs.status().members.find(m => m.stateStr === "PRIMARY").name')
case "$primary" in
  mongo-lhr:*) container=mongo-lhr; port=27017 ;;
  mongo-khi:*) container=mongo-khi; port=27018 ;;
  mongo-isb:*) container=mongo-isb; port=27019 ;;
  *) echo "Unknown primary $primary" >&2; exit 1 ;;
esac
printf 'Primary before failover: %s\n' "$primary" | tee "$OUT/failover-result.txt"
started=$(date +%s)
set +e
docker compose exec -T "$container" mongosh --port "$port" --quiet --eval 'rs.stepDown(60)' >"$OUT/stepdown-output.txt" 2>&1
set -e

for _ in $(seq 1 60); do
  new_primary=$(docker compose exec -T mongo-lhr mongosh --quiet --eval 'try { const p=rs.status().members.find(m => m.stateStr === "PRIMARY"); p ? p.name : "" } catch(e) { "" }')
  if [ -n "$new_primary" ] && [ "$new_primary" != "$primary" ]; then break; fi
  sleep 1
done
ended=$(date +%s)
if [ -z "$new_primary" ] || [ "$new_primary" = "$primary" ]; then
  echo "A replacement primary was not elected" >&2
  exit 1
fi
printf 'Primary after failover: %s\nElection/replacement time: %s seconds\n' "$new_primary" "$((ended-started))" | tee -a "$OUT/failover-result.txt"

docker compose exec -T mongo-lhr mongosh "$URI" --quiet --eval '
const d = db.getSiblingDB("ff_events");
d.failover_probe.replaceOne({_id:"availability-probe"}, {_id:"availability-probe", writtenAt:new Date()}, {upsert:true});
printjson(d.failover_probe.findOne({_id:"availability-probe"}));' | tee "$OUT/post-failover-write.txt"
echo "PASS: replica set elected a new primary and accepted a write"
