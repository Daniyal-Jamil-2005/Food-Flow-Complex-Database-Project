#!/usr/bin/env bash
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/../.."
OUT="experiments/5.4-distributed-commit"

before=$(docker compose exec -T coord-hq psql -U postgres -d ff_dist -Atc "SELECT redeemed_count FROM vouchers WHERE voucher_id=1;")
set +e
docker compose exec -T coord-hq psql -U postgres -d ff_dist -v ON_ERROR_STOP=1 -c "
  BEGIN;
  UPDATE orders SET total_amount = total_amount + 1 WHERE city_id=2 AND order_id=60001;
  UPDATE vouchers SET redeemed_count = redeemed_count + 1 WHERE voucher_id=1;
  INSERT INTO redemptions(city_id, redemption_id, voucher_id, order_id, customer_id)
  VALUES (2, 900000001, 1, 999998, 1);
  SELECT pg_sleep(3);
  COMMIT;
" >"$OUT/commit-failure.txt" 2>&1 &
pid=$!
sleep 1
docker stop w-lhr >/dev/null
wait "$pid"
set -e
cat "$OUT/commit-failure.txt"

docker start w-lhr >/dev/null
for _ in $(seq 1 45); do
  if [ "$(docker inspect --format '{{.State.Health.Status}}' w-lhr)" = "healthy" ]; then break; fi
  sleep 2
done

after=$(docker compose exec -T coord-hq psql -U postgres -d ff_dist -Atc "SELECT redeemed_count FROM vouchers WHERE voucher_id=1;")
redemption_count=$(docker compose exec -T coord-hq psql -U postgres -d ff_dist -Atc "SELECT count(*) FROM redemptions WHERE redemption_id=900000001;")
printf 'Voucher count before=%s after=%s; failed redemption rows=%s\n' "$before" "$after" "$redemption_count" | tee "$OUT/atomicity-result.txt"
if [ "$before" != "$after" ] || [ "$redemption_count" != "0" ]; then
  echo "Distributed transaction was not atomic" >&2
  exit 1
fi

docker compose exec -T coord-hq psql -U postgres -d ff_dist -c "SELECT gid, prepared, owner, database FROM pg_prepared_xacts;" | tee "$OUT/prepared-transactions.txt"
echo "PASS: failure at the commit boundary rolled back both sites"
