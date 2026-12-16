const d = db.getSiblingDB("ff_events");
const id = "nosql-crud-demonstration";
const event = {
  _id: id,
  deliveryId: 1,
  cityId: 1,
  riderId: 1,
  type: "location",
  eventTs: new Date(),
  receivedTs: new Date(),
  seq: 1000000,
  isLate: false,
  isOutOfOrder: false,
  payload: { lat: 31.5, lng: 74.3, battery: 80 }
};
d.tracking_events.deleteOne({ _id: id });
d.tracking_events.insertOne(event);
print("CREATE tracking event");
printjson(d.tracking_events.findOne({ _id: id }));
d.tracking_events.updateOne({ _id: id }, { $set: { "payload.battery": 75 } });
print("READ/UPDATE tracking event");
printjson(d.tracking_events.findOne({ _id: id }, { "payload.battery": 1 }));
d.tracking_events.deleteOne({ _id: id });
print(`DELETE tracking event; remaining=${d.tracking_events.countDocuments({ _id: id })}`);

const reviewId = "nosql-review-crud-demonstration";
d.reviews.deleteOne({ _id: reviewId });
d.reviews.insertOne({
  _id: reviewId,
  orderId: 1,
  cityId: 1,
  customerId: 1,
  restaurantId: 1,
  restaurantName: "Lahore Restaurant 1",
  city: "Lahore",
  rating: 4,
  comment: "CRUD demonstration",
  createdAt: new Date()
});
d.reviews.updateOne({ _id: reviewId }, { $set: { rating: 5 } });
printjson(d.reviews.findOne({ _id: reviewId }));
d.reviews.deleteOne({ _id: reviewId });

print("QUERY 1: latest event per delivery");
printjson(d.tracking_events.aggregate([
  { $match: { deliveryId: 5 } },
  { $sort: { eventTs: -1 } },
  { $group: { _id: "$deliveryId", latestEvent: { $first: "$$ROOT" } } }
]).toArray());

print("QUERY 2: late-event share per city");
printjson(d.tracking_events.aggregate([
  { $group: {
    _id: "$cityId",
    events: { $sum: 1 },
    lateEvents: { $sum: { $cond: ["$isLate", 1, 0] } }
  } },
  { $project: {
    events: 1,
    lateEvents: 1,
    latePercent: { $round: [{ $multiply: [{ $divide: ["$lateEvents", "$events"] }, 100] }, 2] }
  } },
  { $sort: { _id: 1 } }
]).toArray());

print("QUERY 3: average restaurant rating");
printjson(d.reviews.aggregate([
  { $group: { _id: "$restaurantId", averageRating: { $avg: "$rating" }, reviews: { $sum: 1 } } },
  { $sort: { reviews: -1 } },
  { $limit: 5 }
]).toArray());
