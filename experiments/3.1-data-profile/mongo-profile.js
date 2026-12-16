const eventsDb = db.getSiblingDB("ff_events");
const trackingCount = eventsDb.tracking_events.countDocuments({});
const lateCount = eventsDb.tracking_events.countDocuments({ isLate: true });
const outOfOrderCount = eventsDb.tracking_events.countDocuments({ isOutOfOrder: true });
const anomalousCount = eventsDb.tracking_events.countDocuments({
  $or: [{ isLate: true }, { isOutOfOrder: true }]
});

printjson({
  tracking_events: trackingCount,
  reviews: eventsDb.reviews.countDocuments({}),
  late_events: lateCount,
  out_of_order_events: outOfOrderCount,
  distinct_late_or_out_of_order_events: anomalousCount,
  late_or_out_of_order_percent: Number((100 * anomalousCount / trackingCount).toFixed(2))
});

if (trackingCount !== 600000 || anomalousCount / trackingCount < 0.05) {
  throw new Error("MongoDB data profile does not meet assignment thresholds");
}
