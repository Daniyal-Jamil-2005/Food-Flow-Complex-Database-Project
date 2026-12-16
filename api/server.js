import express from "express";
import pg from "pg";
import { MongoClient, Long, Int32 } from "mongodb";
import path from "node:path";
import { fileURLToPath } from "node:url";

const app = express();
const currentDirectory = path.dirname(fileURLToPath(import.meta.url));
app.use(express.json({ limit: "1mb" }));
app.use(express.static(path.join(currentDirectory, "public")));

const pool = new pg.Pool({
  host: process.env.PGHOST || "localhost",
  port: Number(process.env.PGPORT || 5433),
  database: process.env.PGDATABASE || "ff_dist",
  user: process.env.PGUSER || "postgres",
  password: process.env.PGPASSWORD || "foodflow",
  max: 50,
});
const mongo = new MongoClient(process.env.MONGO_URI || "mongodb://localhost:27017/?directConnection=true");
await mongo.connect();
const documents = mongo.db("ff_events");
const trackingEvents = documents.collection("tracking_events");

const ranks = { assigned: 0, picked_up: 1, en_route: 2, delivered: 4 };
async function projectDeliveryStatus(event) {
  const result = await pool.query(
    `UPDATE deliveries SET status=$1,status_rank=$2,status_ts=$3,updated_at=now()
     WHERE city_id=$4 AND delivery_id=$5
       AND (status_rank<$2 OR (status_rank=$2 AND status_ts<$3))`,
    [event.type, ranks[event.type], event.eventTs, String(event.cityId), String(event.deliveryId)],
  );
  if (!result.rowCount) console.warn("Delivery status update skipped", event._id, event.type, String(event.deliveryId));
}
const orderIsolation = process.env.PG_ISOLATION === "serializable" ? "SERIALIZABLE" : "READ COMMITTED";
let idCounter = 0n;
function nextId() {
  const id = BigInt(Date.now()) * 1000n + idCounter;
  idCounter = (idCounter + 1n) % 1000n;
  return id.toString();
}

app.get("/health", async (_req, res) => {
  try {
    await pool.query("SELECT 1");
    await documents.command({ ping: 1 });
    res.json({ status: "ok", postgres: "up", mongodb: "up" });
  } catch (error) {
    res.status(503).json({ status: "unavailable", error: error.message });
  }
});

app.get("/menu", async (req, res) => {
  const cityId = Number(req.query.cityId || 1);
  const result = await pool.query(
    "SELECT city_id AS \"cityId\", item_id AS \"itemId\", restaurant_id AS \"restaurantId\", name, price, stock_qty AS \"stockQty\", is_deal AS \"isDeal\" FROM menu_items WHERE city_id=$1 ORDER BY item_id LIMIT 50",
    [cityId],
  );
  res.json(result.rows);
});

app.get("/riders/free", async (req, res) => {
  const cityId = Number(req.query.cityId || 1);
  const result = await pool.query(
    "SELECT city_id AS \"cityId\", rider_id AS \"riderId\", name FROM delivery_riders WHERE city_id=$1 AND status='free' ORDER BY rider_id LIMIT 1",
    [cityId],
  );
  if (!result.rowCount) return res.status(409).json({ error: "No free rider" });
  res.json(result.rows[0]);
});

app.post("/orders", async (req, res) => {
  const { cityId, customerId, restaurantId, items, idempotencyKey, voucherId } = req.body;
  if (!cityId || !customerId || !restaurantId || !idempotencyKey || !Array.isArray(items) || !items.length) {
    return res.status(400).json({ error: "cityId, customerId, restaurantId, items and idempotencyKey are required" });
  }
  const client = await pool.connect();
  try {
    await client.query(`BEGIN ISOLATION LEVEL ${orderIsolation}`);
    const existing = await client.query(
      "SELECT order_id FROM payments WHERE city_id=$1 AND idempotency_key=$2",
      [cityId, idempotencyKey],
    );
    if (existing.rowCount) {
      await client.query("COMMIT");
      return res.json({ orderId: existing.rows[0].order_id, idempotentReplay: true });
    }

    const orderId = nextId();
    await client.query(
      "INSERT INTO orders(city_id,order_id,customer_id,restaurant_id,voucher_id,status,total_amount) VALUES ($1,$2,$3,$4,$5,'pending',0)",
      [cityId, orderId, customerId, restaurantId, voucherId || null],
    );

    let total = 0;
    for (const item of items) {
      const quantity = Number(item.quantity);
      const updated = await client.query(
        "UPDATE menu_items SET stock_qty=stock_qty-$1, version=version+1 WHERE city_id=$2 AND item_id=$3 AND stock_qty >= $1 RETURNING price",
        [quantity, cityId, item.itemId],
      );
      if (!updated.rowCount) throw new Error(`Insufficient stock or invalid item ${item.itemId}`);
      const price = Number(updated.rows[0].price);
      await client.query(
        "INSERT INTO order_items(city_id,order_id,item_id,quantity,unit_price) VALUES ($1,$2,$3,$4,$5)",
        [cityId, orderId, item.itemId, quantity, price],
      );
      total += quantity * price;
    }

    if (voucherId) {
      const redeemed = await client.query(
        "UPDATE vouchers SET redeemed_count=redeemed_count+1 WHERE voucher_id=$1 AND redeemed_count<max_redemptions RETURNING voucher_id",
        [voucherId],
      );
      if (!redeemed.rowCount) throw new Error(`Voucher ${voucherId} is exhausted`);
      await client.query(
        "INSERT INTO redemptions(city_id,redemption_id,voucher_id,order_id,customer_id) VALUES ($1,$2,$3,$4,$5)",
        [cityId, nextId(), voucherId, orderId, customerId],
      );
    }

    await client.query("UPDATE orders SET status='paid', total_amount=$1 WHERE city_id=$2 AND order_id=$3", [total, cityId, orderId]);
    await client.query(
      "INSERT INTO payments(city_id,payment_id,order_id,idempotency_key,amount,status) VALUES ($1,$2,$3,$4,$5,'paid')",
      [cityId, nextId(), orderId, idempotencyKey, total],
    );
    await client.query("COMMIT");
    res.status(201).json({ orderId, total, idempotentReplay: false });
  } catch (error) {
    console.error("Order failed", error.code, error.message);
    try { await client.query("ROLLBACK"); } catch (rollbackError) { console.error("Rollback failed", rollbackError.message); }
    if (!res.headersSent) res.status(409).json({ error: error.message, code: error.code });
  } finally {
    client.release();
  }
});

app.post("/deliveries", async (req, res) => {
  const { cityId, orderId, riderId } = req.body;
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const rider = await client.query(
      "UPDATE delivery_riders SET status='busy' WHERE city_id=$1 AND rider_id=$2 AND status='free' RETURNING rider_id",
      [cityId, riderId],
    );
    if (!rider.rowCount) throw new Error("Rider is not available");
    const result = await client.query(
      "INSERT INTO deliveries(city_id,delivery_id,order_id,rider_id,status,status_rank,status_ts) VALUES ($1,$2,$3,$4,'assigned',0,now()) RETURNING delivery_id",
      [cityId, nextId(), orderId, riderId],
    );
    await client.query("COMMIT");
    res.status(201).json({ deliveryId: result.rows[0].delivery_id, riderId, status: "assigned" });
  } catch (error) {
    await client.query("ROLLBACK");
    res.status(409).json({ error: error.message });
  } finally {
    client.release();
  }
});

app.get("/deliveries/:cityId/:deliveryId", async (req, res) => {
  const result = await pool.query(
    "SELECT city_id AS \"cityId\", delivery_id AS \"deliveryId\", status, status_rank AS \"statusRank\", status_ts AS \"statusTs\" FROM deliveries WHERE city_id=$1 AND delivery_id=$2",
    [req.params.cityId, req.params.deliveryId],
  );
  if (!result.rowCount) return res.status(404).json({ error: "Delivery not found" });
  res.json(result.rows[0]);
});

app.post("/tracking", async (req, res) => {
  const event = { ...req.body, receivedTs: new Date() };
  event.deliveryId = Long.fromString(String(event.deliveryId));
  event.cityId = new Int32(Number(event.cityId));
  event.riderId = Long.fromString(String(event.riderId));
  event.seq = new Int32(Number(event.seq));
  event.eventTs = new Date(event.eventTs);
  event.isLate = event.receivedTs - event.eventTs > 5 * 60 * 1000;
  try {
    await trackingEvents.insertOne(event);
    if (event.type in ranks) await projectDeliveryStatus(event);
    res.status(201).json({ inserted: true, eventId: event._id, isLate: event.isLate });
  } catch (error) {
    if (error.code === 11000) return res.json({ inserted: false, duplicate: true, eventId: event._id });
    res.status(400).json({ error: error.message });
  }
});

app.post("/reviews", async (req, res) => {
  const { orderId, cityId, customerId, restaurantId, rating, comment } = req.body;
  const order = await pool.query("SELECT 1 FROM orders WHERE city_id=$1 AND order_id=$2 AND customer_id=$3", [cityId, orderId, customerId]);
  if (!order.rowCount) return res.status(404).json({ error: "Order/customer mismatch" });
  const review = {
    _id: `review-api-${orderId}`,
    orderId: Long.fromString(String(orderId)),
    cityId: new Int32(Number(cityId)),
    customerId: Long.fromString(String(customerId)),
    restaurantId: Long.fromString(String(restaurantId)),
    restaurantName: "FoodFlow restaurant",
    city: cityId === 1 ? "Lahore" : cityId === 2 ? "Karachi" : "Islamabad",
    rating: new Int32(Number(rating)), comment: comment || "", createdAt: new Date(),
  };
  try {
    await documents.collection("reviews").insertOne(review);
    res.status(201).json({ inserted: true, reviewId: review._id });
  } catch (error) {
    if (error.code === 11000) return res.json({ inserted: false, duplicate: true, reviewId: review._id });
    res.status(400).json({ error: error.message });
  }
});

app.get("/reports/sales", async (_req, res) => {
  const result = await pool.query(
    "SELECT o.city_id AS \"cityId\", r.name AS restaurant, count(*) AS orders, sum(o.total_amount)::numeric(16,2) AS sales FROM orders o JOIN restaurants r ON r.restaurant_id=o.restaurant_id WHERE o.status IN ('paid','delivered') GROUP BY o.city_id,r.name ORDER BY sales DESC LIMIT 10",
  );
  res.json(result.rows);
});

async function runIngestor() {
  const state = documents.collection("ingestor_state");
  const saved = await state.findOne({ _id: "tracking-status" });
  const options = { fullDocument: "updateLookup" };
  if (saved?.resumeToken) options.resumeAfter = saved.resumeToken;
  const stream = trackingEvents.watch([{ $match: { operationType: "insert" } }], options);
  for await (const change of stream) {
    const event = change.fullDocument;
    if (!(event.type in ranks)) continue;
    await projectDeliveryStatus(event);
    await state.replaceOne(
      { _id: "tracking-status" },
      { _id: "tracking-status", resumeToken: change._id, updatedAt: new Date() },
      { upsert: true },
    );
  }
}

function startIngestor() {
  runIngestor().catch((error) => {
    console.error("Tracking ingestor restarted", error.message);
    setTimeout(startIngestor, 2000);
  });
}
startIngestor();

const port = Number(process.env.PORT || 8080);
app.listen(port, "0.0.0.0", () => console.log(`FoodFlow API listening on ${port}`));
