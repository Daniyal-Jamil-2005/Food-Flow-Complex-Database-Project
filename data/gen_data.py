#!/usr/bin/env python3
import argparse
import csv
import hashlib
import json
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path

SEED = 24051022
BASE_TIME = datetime(2026, 11, 1, 12, 0, 0, tzinfo=timezone.utc)
CITIES = [
    (1, "LHR", "Lahore", 600, 20000, 1200, 60000, 6),
    (2, "KHI", "Karachi", 525, 17500, 1050, 52500, 5),
    (3, "ISB", "Islamabad", 375, 12500, 750, 37500, 4),
]


def timestamp(value):
    return value.isoformat()


def csv_writer(path, fieldnames):
    handle = path.open("w", newline="", encoding="utf-8")
    writer = csv.DictWriter(handle, fieldnames=fieldnames)
    writer.writeheader()
    return handle, writer


def main():
    parser = argparse.ArgumentParser(description="Generate the FoodFlow assignment dataset")
    parser.add_argument("--seed", type=int, default=SEED)
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parent / "generated")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    output = args.output
    output.mkdir(parents=True, exist_ok=True)
    generated_names = [
        "cities.csv", "restaurants.csv", "customers.csv", "menu_items.csv",
        "delivery_riders.csv", "vouchers.csv", "orders.csv", "order_items.csv",
        "payments.csv", "payment_replays.jsonl", "deliveries.csv", "redemptions.csv",
        "reviews.jsonl", "tracking_events.jsonl", "tracking_replays.jsonl", "manifest.json",
    ]
    for name in generated_names:
        (output / name).unlink(missing_ok=True)

    print(f"Generating FoodFlow data with seed {args.seed} in {output}")

    handle, writer = csv_writer(output / "cities.csv", ["city_id", "code", "name"])
    for city_id, code, name, *_ in CITIES:
        writer.writerow({"city_id": city_id, "code": code, "name": name})
    handle.close()

    restaurants = []
    restaurant_ids_by_city = {}
    hot_restaurants_by_city = {}
    regular_restaurants_by_city = {}
    restaurant_id = 1
    handle, writer = csv_writer(
        output / "restaurants.csv",
        ["restaurant_id", "city_id", "name", "address", "active"],
    )
    for city_id, code, name, restaurant_count, *_ , hot_count in CITIES:
        city_restaurants = list(range(restaurant_id, restaurant_id + restaurant_count))
        restaurant_ids_by_city[city_id] = city_restaurants
        hot_restaurants_by_city[city_id] = city_restaurants[:hot_count]
        regular_restaurants_by_city[city_id] = city_restaurants[hot_count:]
        for current_id in city_restaurants:
            restaurants.append({"restaurant_id": current_id, "city_id": city_id, "name": f"{name} Restaurant {current_id}"})
            writer.writerow({
                "restaurant_id": current_id,
                "city_id": city_id,
                "name": f"{name} Restaurant {current_id}",
                "address": f"{current_id} Food Street, {name}",
                "active": True,
            })
        restaurant_id += restaurant_count
    handle.close()

    customer_ids_by_city = {}
    customers = {}
    customer_id = 1
    handle, writer = csv_writer(
        output / "customers.csv",
        ["city_id", "customer_id", "name", "phone", "address", "created_at"],
    )
    for city_id, code, name, _, customer_count, *_ in CITIES:
        ids = list(range(customer_id, customer_id + customer_count))
        customer_ids_by_city[city_id] = ids
        for current_id in ids:
            customers[current_id] = city_id
            writer.writerow({
                "city_id": city_id,
                "customer_id": current_id,
                "name": f"Customer {current_id}",
                "phone": f"+923{rng.randrange(100000000, 999999999)}",
                "address": f"House {current_id % 1000}, Sector {current_id % 50}, {name}",
                "created_at": timestamp(BASE_TIME - timedelta(days=rng.randrange(30, 365))),
            })
        customer_id += customer_count
    handle.close()

    menu_by_restaurant = {}
    menu_prices = {}
    item_id = 1
    handle, writer = csv_writer(
        output / "menu_items.csv",
        ["city_id", "item_id", "restaurant_id", "name", "price", "stock_qty", "is_deal", "version"],
    )
    for restaurant in restaurants:
        items = list(range(item_id, item_id + 20))
        menu_by_restaurant[restaurant["restaurant_id"]] = items
        for position, current_id in enumerate(items):
            price = float(rng.randrange(250, 2500, 50))
            menu_prices[current_id] = price
            is_deal = position == 0
            writer.writerow({
                "city_id": restaurant["city_id"],
                "item_id": current_id,
                "restaurant_id": restaurant["restaurant_id"],
                "name": f"{'Iftar Deal' if is_deal else 'Menu Item'} {current_id}",
                "price": f"{price:.2f}",
                "stock_qty": 10000 if is_deal else 5000,
                "is_deal": is_deal,
                "version": 0,
            })
        item_id += 20
    handle.close()

    rider_ids_by_city = {}
    rider_id = 1
    handle, writer = csv_writer(
        output / "delivery_riders.csv",
        ["city_id", "rider_id", "name", "phone", "status"],
    )
    for city_id, code, name, _, _, rider_count, *_ in CITIES:
        ids = list(range(rider_id, rider_id + rider_count))
        rider_ids_by_city[city_id] = ids
        for current_id in ids:
            writer.writerow({
                "city_id": city_id,
                "rider_id": current_id,
                "name": f"Rider {current_id}",
                "phone": f"+923{rng.randrange(100000000, 999999999)}",
                "status": "free",
            })
        rider_id += rider_count
    handle.close()

    handle, writer = csv_writer(
        output / "vouchers.csv",
        ["voucher_id", "code", "description", "discount_percent", "max_redemptions", "redeemed_count"],
    )
    for voucher_id in range(1, 101):
        writer.writerow({
            "voucher_id": voucher_id,
            "code": f"IFTAR-{voucher_id:03d}",
            "description": "National Ramadan discount campaign",
            "discount_percent": "10.00",
            "max_redemptions": 500,
            "redeemed_count": 300,
        })
    handle.close()

    orders = []
    order_id = 1
    orders_handle, orders_writer = csv_writer(
        output / "orders.csv",
        ["city_id", "order_id", "customer_id", "restaurant_id", "voucher_id", "status", "total_amount", "created_at"],
    )
    items_handle, items_writer = csv_writer(
        output / "order_items.csv",
        ["city_id", "order_id", "item_id", "quantity", "unit_price"],
    )
    for city_id, code, name, _, _, _, order_count, _hot_count in CITIES:
        hot_count = (order_count * 40) // 100
        for city_order_index in range(order_count):
            if city_order_index < hot_count:
                restaurant_id = rng.choice(hot_restaurants_by_city[city_id])
            else:
                restaurant_id = rng.choice(regular_restaurants_by_city[city_id])
            customer_id = rng.choice(customer_ids_by_city[city_id])
            item_count = 3 if order_id <= 75000 else 2
            selected_items = rng.sample(menu_by_restaurant[restaurant_id], item_count)
            total = 0.0
            for selected_item in selected_items:
                quantity = rng.randrange(1, 4)
                unit_price = menu_prices[selected_item]
                total += quantity * unit_price
                items_writer.writerow({
                    "city_id": city_id,
                    "order_id": order_id,
                    "item_id": selected_item,
                    "quantity": quantity,
                    "unit_price": f"{unit_price:.2f}",
                })
            created_at = BASE_TIME + timedelta(seconds=order_id * 30)
            status = "delivered" if order_id <= 135000 else "paid"
            voucher_id = ((order_id - 1) % 100) + 1 if order_id <= 30000 else None
            order = {
                "city_id": city_id,
                "order_id": order_id,
                "customer_id": customer_id,
                "restaurant_id": restaurant_id,
                "voucher_id": voucher_id,
                "status": status,
                "total_amount": f"{total:.2f}",
                "created_at": timestamp(created_at),
            }
            orders_writer.writerow(order)
            orders.append(order)
            order_id += 1
    orders_handle.close()
    items_handle.close()

    payment_id = 1
    handle, writer = csv_writer(
        output / "payments.csv",
        ["city_id", "payment_id", "order_id", "idempotency_key", "amount", "status", "created_at"],
    )
    for order in orders:
        writer.writerow({
            "city_id": order["city_id"],
            "payment_id": payment_id,
            "order_id": order["order_id"],
            "idempotency_key": f"pay-{order['order_id']}",
            "amount": order["total_amount"],
            "status": "paid",
            "created_at": order["created_at"],
        })
        payment_id += 1
    for retry_index in range(15000):
        order = orders[retry_index]
        writer.writerow({
            "city_id": order["city_id"],
            "payment_id": payment_id,
            "order_id": order["order_id"],
            "idempotency_key": f"failed-attempt-{retry_index}",
            "amount": order["total_amount"],
            "status": "failed",
            "created_at": order["created_at"],
        })
        payment_id += 1
    handle.close()

    with (output / "payment_replays.jsonl").open("w", encoding="utf-8") as replay_file:
        for replay_index in range(16500):
            order = orders[replay_index]
            replay_file.write(json.dumps({
                "orderId": order["order_id"],
                "cityId": order["city_id"],
                "idempotencyKey": f"pay-{order['order_id']}",
                "attemptedAt": timestamp(BASE_TIME + timedelta(days=2, seconds=replay_index)),
            }, separators=(",", ":")) + "\n")

    deliveries = []
    delivery_id = 1
    handle, writer = csv_writer(
        output / "deliveries.csv",
        ["city_id", "delivery_id", "order_id", "rider_id", "status", "status_rank", "status_ts", "updated_at"],
    )
    for order in orders[:140000]:
        is_delivered = order["order_id"] <= 135000
        rider_id = rider_ids_by_city[order["city_id"]][delivery_id % len(rider_ids_by_city[order["city_id"]])]
        status = "delivered" if is_delivered else "en_route"
        status_rank = 4 if is_delivered else 2
        status_ts = datetime.fromisoformat(order["created_at"]) + timedelta(minutes=45 if is_delivered else 15)
        delivery = {
            "city_id": order["city_id"],
            "delivery_id": delivery_id,
            "order_id": order["order_id"],
            "rider_id": rider_id,
            "status": status,
            "status_rank": status_rank,
            "status_ts": timestamp(status_ts),
            "updated_at": timestamp(status_ts),
        }
        writer.writerow(delivery)
        deliveries.append(delivery)
        delivery_id += 1
    handle.close()

    handle, writer = csv_writer(
        output / "redemptions.csv",
        ["city_id", "redemption_id", "voucher_id", "order_id", "customer_id", "redeemed_at"],
    )
    for redemption_id, order in enumerate(orders[:30000], start=1):
        writer.writerow({
            "city_id": order["city_id"],
            "redemption_id": redemption_id,
            "voucher_id": order["voucher_id"],
            "order_id": order["order_id"],
            "customer_id": order["customer_id"],
            "redeemed_at": order["created_at"],
        })
    handle.close()

    review_orders = rng.sample(orders[:135000], 45000)
    with (output / "reviews.jsonl").open("w", encoding="utf-8") as review_file:
        for review_id, order in enumerate(review_orders, start=1):
            restaurant = restaurants[order["restaurant_id"] - 1]
            city_name = next(city[2] for city in CITIES if city[0] == order["city_id"])
            document = {
                "_id": f"review-{review_id}",
                "orderId": order["order_id"],
                "cityId": order["city_id"],
                "customerId": order["customer_id"],
                "restaurantId": order["restaurant_id"],
                "restaurantName": restaurant["name"],
                "city": city_name,
                "rating": rng.randrange(1, 6),
                "comment": rng.choice(["Great food", "Delivered on time", "Good value", "Fresh and hot", "Could be improved"]),
                "createdAt": {"$date": timestamp(datetime.fromisoformat(order["created_at"]) + timedelta(hours=2))},
            }
            review_file.write(json.dumps(document, separators=(",", ":")) + "\n")

    late_count = 0
    out_of_order_count = 0
    duplicate_count = 0
    event_id = 1
    with (output / "tracking_events.jsonl").open("w", encoding="utf-8") as event_file, \
         (output / "tracking_replays.jsonl").open("w", encoding="utf-8") as replay_file:
        for delivery in deliveries:
            base_event_time = datetime.fromisoformat(delivery["status_ts"]) - timedelta(minutes=30)
            final_type = "delivered" if delivery["status"] == "delivered" else "location"
            types = ["assigned", "picked_up", "en_route", final_type]
            if delivery["delivery_id"] <= 40000:
                types.append("location")
            delivery_events = []
            for sequence, event_type in enumerate(types, start=1):
                event_time = base_event_time + timedelta(minutes=(sequence - 1) * 7)
                is_late = event_id % 10 == 0
                received_time = event_time + timedelta(minutes=20 if is_late else 1)
                document = {
                    "_id": f"event-{event_id}",
                    "deliveryId": delivery["delivery_id"],
                    "cityId": delivery["city_id"],
                    "riderId": delivery["rider_id"],
                    "type": event_type,
                    "eventTs": {"$date": timestamp(event_time)},
                    "receivedTs": {"$date": timestamp(received_time)},
                    "seq": sequence,
                    "isLate": is_late,
                    "isOutOfOrder": False,
                    "payload": {
                        "lat": round(24.8 + rng.random() * 6.8, 6),
                        "lng": round(67.0 + rng.random() * 7.6, 6),
                        "battery": rng.randrange(20, 101),
                    },
                }
                if event_type == "location":
                    document["payload"]["note"] = "GPS heartbeat"
                delivery_events.append(document)
                event_id += 1
            if delivery["delivery_id"] % 5 == 0:
                delivery_events[0], delivery_events[1] = delivery_events[1], delivery_events[0]
                delivery_events[0]["isOutOfOrder"] = True
                delivery_events[1]["isOutOfOrder"] = True
                out_of_order_count += 2
            for document in delivery_events:
                if document["isLate"]:
                    late_count += 1
                line = json.dumps(document, separators=(",", ":"))
                event_file.write(line + "\n")
                if int(document["_id"].split("-")[-1]) % 10 == 0:
                    replay_file.write(line + "\n")
                    duplicate_count += 1

    data_counts = {
        "customers": 50000,
        "restaurants": 1500,
        "menu_items": 30000,
        "delivery_riders": 3000,
        "orders": 150000,
        "order_items": 375000,
        "payments": 165000,
        "deliveries": 140000,
        "vouchers": 100,
        "redemptions": 30000,
        "reviews": 45000,
        "tracking_events": 600000,
    }
    checksums = {}
    for file_path in sorted(output.iterdir()):
        if file_path.is_file():
            digest = hashlib.sha256()
            with file_path.open("rb") as source:
                for block in iter(lambda: source.read(1024 * 1024), b""):
                    digest.update(block)
            checksums[file_path.name] = digest.hexdigest()

    manifest = {
        "seed": args.seed,
        "stored_record_counts": data_counts,
        "total_stored_records": sum(data_counts.values()),
        "skew": {
            "key": "orders.restaurant_id",
            "hot_restaurants": 15,
            "restaurant_count": 1500,
            "orders_at_hot_restaurants": 60000,
            "hot_share": 0.40,
        },
        "anomalies": {
            "late_tracking_events": late_count,
            "out_of_order_tracking_events": out_of_order_count,
            "duplicate_tracking_replay_attempts": duplicate_count,
            "duplicate_payment_replay_attempts": 16500,
        },
        "sha256": checksums,
    }
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(json.dumps({"total_stored_records": manifest["total_stored_records"], **manifest["anomalies"]}, indent=2))


if __name__ == "__main__":
    main()
