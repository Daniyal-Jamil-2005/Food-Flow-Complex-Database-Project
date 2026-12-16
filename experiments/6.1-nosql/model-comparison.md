# Part 6.1 — Model decisions

| Model | FoodFlow fit | Decision |
|---|---|---|
| Relational | Orders, items, payments, stock, vouchers, riders and deliveries need constraints, joins and multi-row ACID | **Use PostgreSQL/Citus.** Conditional stock and voucher updates plus idempotency keys protect financial correctness. |
| Document | Tracking payloads vary by event type and reviews are read as self-contained documents | **Use MongoDB.** Event `_id` provides idempotent replay; restaurant name/city is embedded in reviews, while order/customer IDs remain references. |
| Key-value | Sessions, idempotency-cache entries and hot feature flags | Useful as a cache, but not the system of record for payments or stock because business constraints and joins are required. |
| Column-family | Very large append-only city telemetry and time-series scans | Could replace tracking if write volume outgrows MongoDB, but would add another technology and weaker ad-hoc document querying. |
| Graph | Restaurant/customer referral networks and route relationships | Not a core fit: current queries are city aggregates and delivery timelines, not multi-hop traversals. |
| Warehouse | Historical national sales and forecasting | Materialized views/derived aggregates may become stale; operational money and stock remain relational. |

## Why relational is better for payment and stock

Order placement changes an order, its items, menu stock and payment atomically. PostgreSQL enforces positive quantities, nonnegative stock, foreign keys and idempotency uniqueness in one transaction. MongoDB can perform conditional single-document writes and supports transactions, but reproducing this across Citus-colocated business rules would add coordination without improving the document workload. Tracking is the opposite case: event payload shape varies, writes dominate and an event ID naturally deduplicates replays, making the document model simpler.
