# FoodFlow Project Reference

A simple guide to what each folder and file does in this project.

## Root files

- **`docker-compose.yml`**: Starts the PostgreSQL, Citus, MongoDB, and API containers.
- **`FoodFlow_Proposal.docx`**: The original project proposal.
- **`BULC Logo.png`**: The Bahria University logo used on the report cover.
- **`screenshots.zip`**: A ZIP of the screenshots used as project evidence.
- **`.gitignore`**: Lists files and folders that Git should ignore.

## `api/`

Holds the Node.js API, test scripts, and the FoodFlow web pages.

- **`server.js`**: Runs the FoodFlow API and moves tracking events into Citus.
- **`scenario.js`**: Runs the full order, payment, tracking, review, and report test.
- **`load.js`**: Sends extra requests to test speed and system limits.
- **`package.json`**: Lists API commands and required Node.js packages.
- **`package-lock.json`**: Locks package versions for repeatable setup.
- **`public/index.html`**: The main FoodFlow web page.
- **`public/app.js`**: Browser code that calls the API and updates the page.
- **`public/styles.css`**: Fonts, colors, and layout for the web page.
- **`public/evidence.json`**: Evidence data shown by the web interface.

## `config/`

Holds setup files for MongoDB and PostgreSQL replication.

- **`mongo/setup.js`**: Sets up MongoDB collections and validation rules.
- **`mongo/init-replica-set.js`**: Prepares the three-member MongoDB replica set.
- **`mongo/smoke.js`**: Runs basic MongoDB checks.
- **`postgres/initdb/01-replication.sh`**: Prepares replication on the primary database.
- **`postgres/standby-entrypoint.sh`**: Starts and configures the Lahore standby database.

## `data/`

Holds the data generator.

- **`gen_data.py`**: Creates repeatable test data. A small group of restaurants gets many orders, and some events are late or out of order.

## `Er diagrams/`

Holds diagrams for the database design and deployment.

- **`er.svg`**: The main entity-relationship diagram.
- **`schema.svg`**: Tables, columns, keys, and relationships in the core schema.
- **`physical.svg`**: The Citus table layout and MongoDB document layout.
- **`internals.svg`**: Database parts such as storage, buffers, queries, and transactions.
- **`deploy.svg`**: The API, Citus workers, standby, and MongoDB nodes.

## `experiments/`

Holds Bash test scripts and saved results for smoke tests and data work.

### `4.2-schedules/`

- **`schedules.md`**: Four transactions, two schedules, lock rules, and precedence graphs.

### `4.3-concurrency/`

- **`run.sh`**: Runs lost-update, dirty-read, non-repeatable-read, and phantom tests.
- **`output.txt`**: Combined output from those tests.
- **Other `.txt` files**: The input and result for each separate test.

### `4.4-deadlock/`

- **`run.sh`**: Creates a deadlock and then prevents it with a safe lock order.
- **`deadlock-t1.txt` and `deadlock-t2.txt`**: The two sessions that caused the deadlock.
- **`ordered-t1.txt` and `ordered-t2.txt`**: The successful sessions with a safe lock order.
- **`wait-for-graph.txt`**: Shows which transaction waited for another.
- **`output.txt`**: Combined deadlock test output.

### `4.5-recovery/`

- **`run.sh`**: Runs backup and point-in-time recovery.
- **`objectives.md`**: Recovery targets and limits.
- **`log-analysis.md`**: Redo, undo, and final-value analysis for the sample log.
- **`restore-logs.txt`**: Messages from the restore process.
- **`recovery-target.txt`, `recovery-time.txt`, and `recovered-rows.txt`**: Recovery target, measured time, and restored rows.
- **`output.txt`**: Combined recovery result.

### `5.2-replication/`

- **`run.sh`**: Writes on Lahore primary and reads the value on its standby.
- **`analysis.md`**: Explains replication choices and N/R/W values.

### `5.4-distributed-commit/`

- **`run.sh`**: Stops a worker during a distributed commit and checks rollback.
- **`analysis.md`**: Explains the result and compares it with classic two-phase commit.
- **`commit-failure.txt`, `atomicity-result.txt`, and `prepared-transactions.txt`**: Failure, rollback, and prepared-transaction results.
- **`output.txt`**: Combined distributed-commit output.

### `5.5-failure-partition/`

- **`run.sh`**: Stops Karachi, cuts off Islamabad, and repairs both workers.
- **`national-query-*.txt`**: National query results during failure and after repair.
- **`lahore-during-*.txt`**: Lahore results while another city was unavailable.

### `5.6-availability/`

- **`run.sh`**: Forces a MongoDB primary change and tests a write after failover.
- **`stepdown-output.txt`**: Result of asking the old primary to step down.
- **`failover-result.txt`**: Old primary, new primary, and failover time.
- **`post-failover-write.txt`**: Document written after the new primary took over.

## `sql/`

Holds SQL files for schemas, loading data, queries, and data checks. Some experiment folders also contain Python scripts and saved results.

### `core/`

- **`00-schema.sql`**: Creates the core PostgreSQL tables and rules.
- **`01-objects.sql`**: Creates views, procedures, a function, and triggers.
- **`02-advanced-queries.sql`**: Five advanced SQL queries.
- **`03-load.sql`**: Loads data into the core database.
- **`04-smoke-tests.sql`**: Tests valid and invalid business cases.

### `dist/`

- **`00-cluster.sql`**: Prepares the Citus cluster.
- **`01-schema.sql`**: Creates distributed and reference tables.
- **`02-load.sql`**: Loads data into distributed tables.
- **`03-smoke-tests.sql`**: Tests distributed business rules.
- **`04-vertical-fragments.sql`**: Creates and checks vertical table fragments.

### `3.1-data-profile/`

- **`data-profile.sql`**: Checks row counts and restaurant order share.
- **`mongo-profile.js`**: Checks MongoDB counts and event data.

### `3.2-3.6/`

- **`run_benchmarks.py`**: Runs and times the baseline and improved queries.
- **`indexes.sql`**: Creates B-tree and hash indexes.
- **`fanout.sql`**: Reads B-tree depth and page details.
- **`rejected_index.py`**: Compares full and partial payment-status indexes.
- **`*.plan.json`**: Saved plans for baseline, non-index, and B-tree queries.
- **`benchmark-results.json` and `benchmark-output.txt`**: Query timing results.
- **`fanout-output.txt`**: Saved B-tree page and hash lookup results.
- **`rejected-index-results.json` and `rejected-index-output.txt`**: Index read, write, and size results.

### `3.3-statistics/`

- **`run.sql`**: Tests the plan before and after updating table statistics.
- **`output.txt`**: Shows stale and updated row estimates.

### `4.1-acid/`

- **`acid.sql`**: Tests COMMIT, ROLLBACK, SAVEPOINT, and failed constraints.

### `5.1-fragmentation/`

- **`checks.sql`**: Checks fragment completeness, reconstruction, and overlap.
- **`output.txt`**: Fragment check results and city allocation.

### `5.3-distributed-query/`

- **`query.sql`**: The query that reads data from all three cities.
- **`strategies.sql`**: Compares three distributed join methods.
- **`data-movement.sql`**: Measures row and table payload sizes.
- **`analysis.md`**: Explains transfer cost and the chosen join method.
- **`output.txt` and `data-movement-output.txt`**: Saved query and size results.

## `scripts/`

Holds the main Bash commands used to build and check the project.

- **`setup.sh`**: Sets up the databases and loads the project data.
- **`load_data.sh`**: Loads generated data into the databases.
- **`place_shards.sh`**: Places city and voucher shards on the correct workers.
- **`smoke_tests.sh`**: Runs the main business-rule tests.
- **`verify.sh`**: Checks row counts, skew, nodes, and replication.
- **`audit.sh`**: Runs the full set of final project checks.

## `report/`

Holds evidence and viva material.

- **`Evidence_Appendix.pdf`**: The full screenshot evidence appendix.
- **`Evidence_Appendix.md`**: Maps each project area to raw evidence and official sources.
- **`Evidence_Manifest.md`**: Maps evidence IDs to screenshot files and tasks.
- **`Viva_Guide.md`**: Live commands, demo rules, and questions for the viva.
