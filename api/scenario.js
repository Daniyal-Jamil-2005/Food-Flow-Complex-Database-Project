const base = process.env.API_URL || "http://localhost:8080";

async function call(path, options = {}) {
  const response = await fetch(`${base}${path}`, {
    ...options,
    headers: { "content-type": "application/json", ...(options.headers || {}) },
  });
  const body = await response.json();
  if (!response.ok) throw new Error(`${options.method || "GET"} ${path}: ${response.status} ${JSON.stringify(body)}`);
  return body;
}

const suffix = Date.now();
const menu = await call("/menu?cityId=1");
console.log(JSON.stringify({ step: "browse_menu", item: menu[0] }, null, 2));

const order = await call("/orders", {
  method: "POST",
  body: JSON.stringify({
    cityId: 1,
    customerId: 1,
    restaurantId: 1,
    items: [{ itemId: menu[0].itemId, quantity: 1 }],
    idempotencyKey: `scenario-${suffix}`,
    voucherId: 3,
  }),
});
console.log(JSON.stringify({ step: "place_order_with_cross_node_voucher", order }, null, 2));

const replay = await call("/orders", {
  method: "POST",
  body: JSON.stringify({
    cityId: 1,
    customerId: 1,
    restaurantId: 1,
    items: [{ itemId: menu[0].itemId, quantity: 1 }],
    idempotencyKey: `scenario-${suffix}`,
    voucherId: 3,
  }),
});
console.log(JSON.stringify({ step: "payment_retry", replay }, null, 2));

const rider = await call("/riders/free?cityId=1");
const delivery = await call("/deliveries", {
  method: "POST",
  body: JSON.stringify({ cityId: 1, orderId: order.orderId, riderId: rider.riderId }),
});
console.log(JSON.stringify({ step: "assign_rider", delivery }, null, 2));

const eventBase = {
  deliveryId: delivery.deliveryId,
  cityId: 1,
  riderId: rider.riderId,
  payload: { lat: 31.52, lng: 74.35, battery: 88 },
};
const currentEvent = {
  ...eventBase,
  _id: `scenario-event-${suffix}`,
  type: "en_route",
  eventTs: new Date().toISOString(),
  seq: 2,
  isOutOfOrder: false,
};
console.log(JSON.stringify({ step: "tracking_event", result: await call("/tracking", { method: "POST", body: JSON.stringify(currentEvent) }) }, null, 2));
console.log(JSON.stringify({ step: "duplicate_event", result: await call("/tracking", { method: "POST", body: JSON.stringify(currentEvent) }) }, null, 2));

const lateEvent = {
  ...eventBase,
  _id: `scenario-late-${suffix}`,
  type: "assigned",
  eventTs: new Date(Date.now() - 15 * 60 * 1000).toISOString(),
  seq: 1,
  isOutOfOrder: true,
};
console.log(JSON.stringify({ step: "late_event", result: await call("/tracking", { method: "POST", body: JSON.stringify(lateEvent) }) }, null, 2));
await new Promise((resolve) => setTimeout(resolve, 2000));
console.log(JSON.stringify({ step: "status_after_late_and_duplicate", result: await call(`/deliveries/1/${delivery.deliveryId}`) }, null, 2));

console.log(JSON.stringify({ step: "review", result: await call("/reviews", {
  method: "POST",
  body: JSON.stringify({ orderId: order.orderId, cityId: 1, customerId: 1, restaurantId: 1, rating: 5, comment: "End-to-end scenario" }),
}) }, null, 2));
console.log(JSON.stringify({ step: "sales_report", result: await call("/reports/sales") }, null, 2));
