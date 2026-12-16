const dbName = "ff_events";
const eventsDb = db.getSiblingDB(dbName);

if (!eventsDb.getCollectionNames().includes("tracking_events")) {
eventsDb.createCollection("tracking_events", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "deliveryId", "cityId", "riderId", "type", "eventTs", "receivedTs", "seq", "payload"],
      properties: {
        _id: { bsonType: "string" },
        deliveryId: { bsonType: ["int", "long"] },
        cityId: { bsonType: ["int", "long"] },
        riderId: { bsonType: ["int", "long"] },
        type: { enum: ["assigned", "picked_up", "en_route", "delivered", "location"] },
        eventTs: { bsonType: "date" },
        receivedTs: { bsonType: "date" },
        seq: { bsonType: ["int", "long"] },
        isLate: { bsonType: "bool" },
        isOutOfOrder: { bsonType: "bool" },
        payload: { bsonType: "object" }
      }
    }
  },
  validationAction: "error",
  validationLevel: "moderate"
});
}

if (!eventsDb.getCollectionNames().includes("reviews")) {
eventsDb.createCollection("reviews", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "orderId", "cityId", "customerId", "restaurantId", "restaurantName", "city", "rating", "createdAt"],
      properties: {
        _id: { bsonType: "string" },
        orderId: { bsonType: ["int", "long"] },
        cityId: { bsonType: ["int", "long"] },
        customerId: { bsonType: ["int", "long"] },
        restaurantId: { bsonType: ["int", "long"] },
        restaurantName: { bsonType: "string" },
        city: { bsonType: "string" },
        rating: { bsonType: ["int", "long"], minimum: 1, maximum: 5 },
        comment: { bsonType: "string" },
        createdAt: { bsonType: "date" }
      }
    }
  }
});
}

eventsDb.tracking_events.createIndex({ deliveryId: 1, eventTs: 1 }, { name: "delivery_timeline" });
eventsDb.tracking_events.createIndex({ cityId: 1, receivedTs: 1 }, { name: "city_ingest_timeline" });
eventsDb.tracking_events.createIndex({ deliveryId: 1, seq: 1 }, { name: "delivery_sequence", unique: true });
eventsDb.reviews.createIndex({ restaurantId: 1 }, { name: "restaurant_reviews" });
eventsDb.reviews.createIndex({ orderId: 1, customerId: 1 }, { name: "one_review_per_customer_order", unique: true });

print("MongoDB collections and indexes are ready");
