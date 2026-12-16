# Distributed query calculation

The one-day query covers all three city sites and returns 2,880 orders. Measured order payload is 259,525 bytes and the complete restaurant reference payload is 125,583 bytes: 385,108 bytes before protocol overhead.

The ship-whole setup transferred the distributed rows in 139.189 ms and the restaurants in 16.430 ms. Its local join then took 8.256 ms. Effective end-to-end transfer rates (including query/execution, not a pure network benchmark) were 1.865 MB/s for orders and 7.643 MB/s for restaurants. The final local join is cheap, but shipping entire relations wastes bandwidth when only keys or reference copies are needed.

For an illustrative 50 Mbit/s link, shipping 385,108 bytes requires `385108×8/50000000 = 61.6 ms`, plus round trips and DB execution. This is a WAN estimate, not a measured WAN result. The local Docker network has no `tc netem` delay configured. A 20 ms per-round-trip WAN budget would add at least 40 ms to the semijoin's two phases and disproportionately hurt chatty strategies.

The fragment-and-replicate reference query took 41.684 ms and returned only 246 aggregate bytes in the shown task. The semijoin took 99.036 ms. The non-colocated repartition join took 2.278 seconds and required 16 merge tasks, confirming the cost of redistributing both city-sharded tables. The reference strategy is preferred for this small stable catalog; ship-whole is rejected for routine queries and semijoin is more useful when the selective key set is tiny.

Response-time model: `T ≈ local DB time + round trips×RTT + bytes/effective bandwidth`. Raw measurements are in `output.txt` and `data-movement-output.txt`; cloud/WAN validation remains a stated limitation.
