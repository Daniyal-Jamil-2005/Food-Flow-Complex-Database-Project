# FoodFlow — Multi-City Food Delivery Database

FoodFlow is a database design and implementation project for a multi-city food delivery application. It explores how to model orders, restaurants, menus, payments, deliveries, and tracking events, then scale and protect that data across Lahore, Karachi, and Islamabad.

The project combines a PostgreSQL operational database, a Citus distributed database, and a MongoDB replica set for delivery events and reviews. It includes the schema and database code, repeatable sample-data generation, an API and demonstration UI, experiments, ER and deployment diagrams, and screenshots of the results.

## Architecture

![FoodFlow entity-relationship diagram](Er%20diagrams/er.svg)

- **PostgreSQL 17** stores transactional and core relational data.
- **Citus 14.2** distributes city-based data across three workers.
- **MongoDB 8** stores tracking events and reviews in a replica set.
- **Node.js 24 and Express** provide a local demo API and web interface.
- **Docker Compose** runs the databases and API together.

Additional diagrams are in [`Er diagrams/`](Er%20diagrams/), including the logical schema, physical layout, database internals, and deployment topology.

## What this project explores

- Relational modeling, constraints, views, functions, procedures, and triggers.
- Distributed table design, horizontal and vertical fragmentation, shard placement, and cross-city queries.
- Index and query-plan experiments, data skew, and benchmark comparisons.
- ACID transactions, isolation anomalies, deadlocks, and recovery.
- Replication, failover, node failure, network partitions, and distributed commit behavior.
- NoSQL event modeling and an end-to-end order-to-delivery flow.

The [`experiments/`](experiments/) directory contains runnable experiments and their recorded outputs. The [`screenshots/`](screenshots/) directory preserves the visual evidence, and [`sql/`](sql/) contains schemas, queries, data loading, and checks.

## Run locally

### Prerequisites

- Docker Desktop with Docker Compose
- Python 3
- Bash (Git Bash or WSL on Windows)

From the project directory, generate sample data, start the services, initialize the databases, and load the data with:

```bash
bash scripts/setup.sh
```

The demo UI and API health endpoint are available at [http://localhost:8080](http://localhost:8080) after setup. Database ports are bound to `127.0.0.1` and are intended for local development and experiments only.

Useful commands:

```bash
docker compose ps
bash scripts/verify.sh
bash scripts/smoke_tests.sh
docker compose down
```

## API

The local demo API includes endpoints for menu and rider lookup, order and delivery creation, tracking events, reviews, sales reports, and health checks. See [`api/server.js`](api/server.js) and [`api/scenario.js`](api/scenario.js) for implementation and the end-to-end example.

This is an academic/demo project, not a production deployment. Compose publishes the API and database ports only on the local machine; the services have no public deployment configured. The sample database credentials are for local testing only and must not be reused in production.

## Repository contents

- [`api/`](api/) — API, browser UI, scenario, and load-test scripts.
- [`config/`](config/) — PostgreSQL replication and MongoDB setup.
- [`data/`](data/) — deterministic sample-data generator.
- [`Er diagrams/`](Er%20diagrams/) — logical, physical, and deployment diagrams.
- [`experiments/`](experiments/) — experiments, analysis, and saved outputs.
- [`screenshots/`](screenshots/) — project screenshots.
- [`scripts/`](scripts/) — setup, loading, verification, and test workflows.
- [`sql/`](sql/) — database schema, queries, and checks.
- [`Project Readme.md`](Project%20Readme.md) — detailed guide to the project files.
