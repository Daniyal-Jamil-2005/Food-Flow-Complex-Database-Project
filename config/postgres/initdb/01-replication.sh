#!/usr/bin/env bash
set -euo pipefail

rule="host replication postgres all scram-sha-256"
grep -qxF "$rule" "$PGDATA/pg_hba.conf" || echo "$rule" >> "$PGDATA/pg_hba.conf"
