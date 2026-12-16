# Part 4.2 — FoodFlow schedules

Entities: `S` = deal stock, `V` = national voucher counter, `B` = payment balance, `A` = payment audit. Timestamps make T1 oldest and T4 youngest.

| Transaction | Operations |
|---|---|
| T1 reserve stock | R(S), W(S), R(V), W(S) |
| T2 redeem voucher | R(V), W(V), R(S) |
| T3 pay | R(B), W(B), R(S) |
| T4 refund | R(B), W(B), W(A) |

## Conflict-serializable schedule

`T1 R(S) → T1 W(S) → T1 R(V) → T1 W(S) → T2 R(V) → T2 W(V) → T2 R(S) → T3 R(B) → T3 W(B) → T3 R(S) → T4 R(B) → T4 W(B) → T4 W(A)`

This is the serial order T1 → T2 → T3 → T4. Its precedence graph is:

```text
T1 → T2 (T1 writes V before T2 reads/writes it)
T1 → T2 (T1 writes S before T2 reads it)
T1 → T3 (T1 writes S before T3 reads it)
T3 → T4 (T3 writes B before T4 reads/writes it)
```

The graph is acyclic, so the schedule is conflict serializable. Strict 2PL can produce it because each transaction can acquire all locks and release them at commit in this order. Committing in the same order makes it cascadeless and therefore recoverable.

## Non-serializable schedule

`T1 R(S) → T2 R(S) → T2 W(S) → T1 W(S) → T1 R(V) → T2 R(S) → T2 commit → T1 commit → T3 R(B) → T3 W(B) → T3 R(S) → T4 R(B) → T4 W(B) → T4 W(A)`

The stock operations produce a cycle:

```text
T1 → T2: T1 reads S before T2 overwrites it
T2 → T1: T2 reads and writes S before T1 overwrites it
```

Therefore it is not conflict serializable. Strict 2PL cannot produce this schedule: after T1 takes a shared lock, T2 cannot take its write lock until T1 releases it; T2 cannot then write before T1's final write without violating held-until-commit locking.

### View serializability

Both T1 and T2 read the initial stock value. T1 performs the final stock write. In serial T1 → T2, T2 would read T1's value rather than the initial value. In serial T2 → T1, T1 would read T2's value rather than the initial value. Neither serial order is view equivalent, so the schedule is not view serializable. There are no dirty reads of another transaction's write, so the written schedule is cascadeless; that does not make it serializable.

## Wait-die and wound-wait

PostgreSQL does not implement these policies; this is a required paper simulation using T1 oldest through T4 youngest.

| Lock situation | Wait-die | Wound-wait |
|---|---|---|
| T1 holds S; T2 requests S | T2 waits because it is younger | T2 aborts because a younger requester wounds the older holder |
| T2 holds V; T1 requests V | T1 aborts because it is older | T1 waits because it is older |
| T3 holds B; T4 requests B | T4 waits | T4 aborts |
| T4 holds A; T3 requests A | T3 aborts | T3 waits |

The implemented PostgreSQL deadlock experiment instead uses the server's deadlock detector and consistent lock ordering for prevention.
