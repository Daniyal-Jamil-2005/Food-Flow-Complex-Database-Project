const base = process.env.API_URL || "http://localhost:8080";
const rate = Number(process.env.RATE || 150);
const duration = Number(process.env.DURATION || 30);
const concurrency = Number(process.env.CONCURRENCY || 50);
const total = rate * duration;
const runId = Date.now();
let next = 0;
let succeeded = 0;
let failed = 0;
const latencies = [];
const errors = [];

async function worker() {
  while (true) {
    const id = next++;
    if (id >= total) return;
    const scheduledAt = testStarted + (id * 1000) / rate;
    const delay = scheduledAt - performance.now();
    if (delay > 0) await new Promise((resolve) => setTimeout(resolve, delay));
    const started = performance.now();
    try {
      const response = await fetch(`${base}/orders`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          cityId: 1,
          customerId: (id % 20000) + 1,
          restaurantId: 1,
          items: [{ itemId: 1, quantity: 1 }],
          idempotencyKey: `load-${runId}-${id}`,
        }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(JSON.stringify(body));
      succeeded++;
    } catch (error) {
      failed++;
      errors.push(error.cause ? `${error.cause.code || error.cause.message}: ${error.cause.message}` : error.message);
    } finally {
      latencies.push(performance.now() - started);
    }
  }
}

const testStarted = performance.now();
await Promise.all(Array.from({ length: concurrency }, worker));
const elapsed = (performance.now() - testStarted) / 1000;
latencies.sort((a, b) => a - b);
const percentile = (p) => latencies[Math.min(latencies.length - 1, Math.floor((latencies.length - 1) * p))] || 0;
const result = {
  requestedRatePerSecond: rate,
  requestedDurationSeconds: duration,
  attempted: total,
  succeeded,
  failed,
  actualThroughputPerSecond: total / elapsed,
  medianLatencyMs: percentile(0.5),
  p95LatencyMs: percentile(0.95),
  maxLatencyMs: percentile(1),
  elapsedSeconds: elapsed,
  errors: errors.slice(0, 10),
};
console.log(JSON.stringify(result, null, 2));
if (failed) process.exitCode = 1;
