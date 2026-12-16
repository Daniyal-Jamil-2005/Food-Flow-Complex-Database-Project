# Part 4.5 — Write-ahead log analysis

Initial values: stock `S=10`, voucher `V=100`, balance `B=500`. Each write-ahead log record is forced to stable storage before the corresponding dirty data page may be flushed.

| LSN | Transaction | Log record | Data page state before crash |
|---|---|---|---|
| 1 | T1 | `<T1, S, 10, 9>` | Dirty page not flushed |
| 2 | T2 | `<T2, V, 100, 99>` | Dirty page flushed |
| 3 | T3 | `<T3, B, 500, 450>` | Dirty page not flushed |
| 4 | T1 | `<T1 commit>` | Commit record forced |
| 5 | T4 | `<T4, S, 9, 8>` | Dirty page not flushed |
| 6 | Checkpoint | Active: T2, T3, T4 | Checkpoint stored |
| 7 | T2 | `<T2 commit>` | Commit record forced |
| 8 | T5 | `<T5, B, 450, 400>` | Dirty page not flushed |
| 9 | T3 | `<T3, S, 8, 7>` | Dirty page not flushed |
| 10 | T6 | `<T6, V, 99, 98>` | Dirty page flushed |
| 11 | T5 | `<T5 abort>` | Abort logged |
| 12 | Crash | System crashes before T3, T4 or T6 commits | — |

## Recovery

- **Redo set:** T1, T2, T3, T4, T5 and T6 are examined from the checkpoint. Committed T1 and T2 must be durable. Updates whose dirty pages were not flushed must be redone even for losers before they are undone.
- **Winners:** T1 and T2.
- **Undo set:** active T3, T4 and T6. T5 already has an abort record and its balance update is rolled back as part of abort completion.
- **Final committed values:** `S=9` from committed T1; `V=99` from committed T2; `B=500` after undoing T3/T5's uncommitted balance changes. T4's stock update, T3's stock update and T6's voucher update are undone.

If the WAL rule were violated, a dirty page containing T2's voucher decrement could reach disk before T2's log record. A crash could then leave a changed value with no redo record capable of reconstructing it. Conversely, an uncommitted update could reach disk without a log record proving what value must be undone. The WAL protocol is what makes atomicity and durability possible across the crash.

The executable `run.sh` in this directory supplements this paper log with a real `pg_basebackup` and WAL-archive point-in-time restore, recording the target, recovered rows and measured startup time.
