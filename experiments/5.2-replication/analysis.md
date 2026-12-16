# Part 5.2 — Replication and N/R/W analysis

| Data | Strategy | N, R, W and read behaviour |
|---|---|---|
| Lahore orders and national vouchers | PostgreSQL streaming standby, synchronous commit | N=2. A synchronous commit is acknowledged by primary and standby, so W=2. Primary reads have R=1 and R+W=3>N. A standby read can still be behind unless replay visibility is confirmed; use primary reads for read-your-write or test `remote_apply`. |
| Karachi and Islamabad orders | Primary only in this project | N=1. No hot-standby claim is made. Failure requires restore and has a worse RTO than Lahore. |
| Cities and restaurants | Citus reference tables on all three workers | N=3. Writes are coordinated to every worker (W=3), local reads R=1, so R+W>N. A partitioned reference-table write fails rather than accepting divergent catalogs. |
| Tracking/reviews | MongoDB replica set, compare `w:1` and `w:"majority"` | N=3. With W=1 and secondary R=1, R+W=2<N: stale reads and acknowledged-write loss are possible. With W=2 and majority-read R=2, R+W=4>N. Primary reads and secondary reads must be analyzed separately rather than calling all MongoDB operations AP. |
| Sales reports | Derived/materialized aggregates | Staleness is a business decision, not another synchronous replica. Refresh cost is traded for a sub-millisecond read in the measured core example. |

The executable `run.sh` demonstrates a value written on `w-lhr` being read on `w-lhr-sb` and captures `pg_stat_replication` write/flush/replay lag. The availability experiment demonstrates a MongoDB primary election and post-election write.
