const eventsDb = db.getSiblingDB("ff_events");
const event = eventsDb.tracking_events.findOne({});
if (!event) {
  throw new Error("No tracking event available for smoke test");
}

let duplicateRejected = false;
try {
  eventsDb.tracking_events.insertOne(event);
} catch (error) {
  if (error.code === 11000 || error.writeErrors?.[0]?.code === 11000) {
    duplicateRejected = true;
  } else {
    throw error;
  }
}
if (!duplicateRejected) {
  throw new Error("Duplicate event was not rejected");
}
print("PASS: duplicate tracking event rejected by _id");

const lateEvents = eventsDb.tracking_events.countDocuments({ isLate: true });
const outOfOrderEvents = eventsDb.tracking_events.countDocuments({ isOutOfOrder: true });
if (lateEvents < 30000 || outOfOrderEvents < 30000) {
  throw new Error("Tracking anomaly thresholds not met");
}
print(`PASS: ${lateEvents} late and ${outOfOrderEvents} out-of-order events`);

const latest = eventsDb.tracking_events.aggregate([
  { $match: { deliveryId: event.deliveryId } },
  { $sort: { eventTs: -1 } },
  { $group: { _id: "$deliveryId", latestEvent: { $first: "$$ROOT" } } },
  { $limit: 1 }
]).toArray();
printjson(latest);

const ratings = eventsDb.reviews.aggregate([
  { $group: { _id: "$restaurantId", averageRating: { $avg: "$rating" }, reviews: { $sum: 1 } } },
  { $sort: { reviews: -1 } },
  { $limit: 3 }
]).toArray();
printjson(ratings);
