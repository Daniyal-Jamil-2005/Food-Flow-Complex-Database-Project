# Distributed commit analysis

Citus coordinates distributed writes through worker transactions and two-phase commit where required. The coordinator first prepares participating workers and then commits them; metadata and recovery processing handle unresolved outcomes. Single-shard writes can avoid a distributed two-phase exchange.

The experiment updates Karachi and Lahore, stops Lahore at the commit boundary, and verifies that the voucher count and inserted redemption are both absent after repair. This is an atomic commit-boundary failure demonstration, not a claim that the coordinator died after every worker had prepared.

Classic 2PC is atomic but can block: after workers prepare, they hold locks until the coordinator's decision arrives. A coordinator loss at that point may require administrator intervention. Citus recovery handles many worker failures but does not turn the single coordinator into a consensus-replicated service. CockroachDB/YugabyteDB use consensus groups to continue with a majority, while a saga would split the order/voucher operation into local steps and require compensation rather than atomic prepared commits. The voucher cap favours 2PC's refusal/rollback semantics over a saga that could temporarily redeem and later compensate.
