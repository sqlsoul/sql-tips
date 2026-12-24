---
layout: default
title: "A PostgreSQL Health Check in Twelve Queries"
description: "Twelve read-only SQL queries to check PostgreSQL health: connections, replication, locks, deadlocks, cache, slow queries, dead tuples, and unused indexes."
tags: 
- PostgreSQL
- Postgres
- Database
- PostgreSQL Health Check
---

# A PostgreSQL Health Check in Twelve Queries

Tested SQL, what each result tells you, and a suggested order of investigation. All queries are bundled into one runnable script, [healthcheck.sql](https://github.com/sqlsoul/sql-tips/blob/main/assets/healthcheck.sql).

## Scope and prerequisites

- **Read-only.** None of the queries change data or settings. The script sets `statement_timeout = 60s` and `lock_timeout = 5s` for the current session and resets them before the last check.
- **PostgreSQL 14+.** Tested on PostgreSQL 15.2. See [Version notes](#version-notes) for differences between releases.
- **Privileges.** Connect as a superuser or as a role that is a member of `pg_monitor`. Without it, `pg_stat_activity` and `pg_stat_statements` hide the query text of other users' sessions.
- **Scope per query.** Checks 1–9 and 11a are cluster-wide. Checks 10, 11b and 12 read per-database statistics, so they cover only the database the connection is using.
- **Statistics are cumulative.** Most counters (rollbacks, deadlocks, cache hits, index scans, statement timings) accumulate from the last `stats_reset`, or from the last crash or immediate shutdown, which also discards them. Before reading any ratio, check how long the counters have been collecting. A single snapshot shows totals, and running the script twice an hour apart and comparing shows the rates.

## How to run in dbForge Studio for PostgreSQL

The script runs in [dbForge Studio for PostgreSQL](https://www.devart.com/dbforge/postgresql/studio/) or any other SQL client.

1. Connect to the server with a role that has the privileges listed above.
2. Open a new SQL document and select the database you want to check. Checks 10, 11b and 12 read the statistics of this database.
3. Open [healthcheck.sql](https://github.com/sqlsoul/sql-tips/blob/main/assets/healthcheck.sql) in the document, or paste the queries from this article, and execute the script. Each `SELECT` returns its own result set. To run a single check, execute only its query.
4. To check another database, switch the document to it and run checks 10, 11b and 12 again. The other checks are cluster-wide, so running them once is enough.

Notes on the script:

- **Plain SQL.** The script has no client-specific commands, so the same file works in any SQL client.
- **Check 5 threshold.** It is the literal `interval '5 minutes'` in the `WHERE` clause. Edit it to match the workload.
- **Check 9 runs last.** It reads `pg_stat_statements`. If the extension is not installed in the current database, that query fails with `relation "pg_stat_statements" does not exist`, and the preceding statement returns no rows. All the other checks have already run by then.
- **Comparing runs.** To compare two runs, save or export the result sets of the first run before running the script again.

The queries below are the same as in the script, so you can run each one on its own.

---

## Part 1. The basics: server, size, connections, replication

### 1. Check the server availability and version

**Question:** Is the server up, what version is it running, how long has it been running, and is it a primary or a standby? Which key settings were changed from their defaults?

```sql
SELECT
    current_setting('server_version')                        AS server_version,
    pg_postmaster_start_time()                               AS started_at,
    date_trunc('second', now() - pg_postmaster_start_time()) AS uptime,
    pg_is_in_recovery()                                      AS is_standby,
    current_database()                                       AS connected_to,
    current_user                                             AS connected_as;

SELECT name, current_setting(name) AS value, source, pending_restart
FROM pg_settings
WHERE name IN (
    'max_connections', 'shared_buffers', 'effective_cache_size',
    'work_mem', 'maintenance_work_mem', 'max_wal_size', 'checkpoint_timeout',
    'wal_level', 'max_wal_senders', 'autovacuum', 'autovacuum_max_workers',
    'autovacuum_vacuum_scale_factor', 'autovacuum_freeze_max_age',
    'idle_in_transaction_session_timeout', 'log_min_duration_statement',
    'track_io_timing', 'shared_preload_libraries')
ORDER BY name;
```

**How to read it**

- If the query returns at all, the server is reachable and accepts connections. Everything after this point assumes it does.
- **`server_version`**: check the major version against the PostgreSQL support policy and the minor version against the latest release. An old minor version usually means patching has stopped.
- **`uptime`**: a very short uptime on a server described as "stable" points to an unplanned restart, so look in the server log. Uptime also tells you how far back the cumulative statistics can go.
- **`is_standby = true`**: you are on a replica. Writes, `pg_stat_statements` resets and some checks behave differently, so find the primary as well.
- **`source`**: shows who changed a setting, for example `configuration file`, `default` or `database`. A server where almost everything is `default` has probably never been tuned. `shared_buffers = 128MB` on a large machine is a common sign of this.
- **`pending_restart = true`**: someone edited the configuration but never restarted. The running server does not match the config file. Do not rely on `false` alone. On the Windows test server, the flag showed only in sessions that were already connected when the configuration was reloaded, and new sessions showed `false`. A superuser can confirm pending changes from any session with `SELECT name, setting, error FROM pg_file_settings WHERE error IS NOT NULL;`. Each change that waits for a restart appears there with `setting could not be applied`.
- **Settings that matter for the rest of this check:**
  - `autovacuum = off` is a serious finding on its own.
  - `track_io_timing = off` means no I/O timings in `pg_stat_statements`.
  - If `shared_preload_libraries` lacks `pg_stat_statements`, check 9 has nothing to report.
  - `idle_in_transaction_session_timeout = 0` means nothing protects the server from abandoned transactions.

### 2. Check database sizes

**Question:** Which databases exist, who owns them, and where is the disk space?

```sql
SELECT
    d.datname                                              AS database,
    pg_get_userbyid(d.datdba)                              AS owner,
    pg_size_pretty(pg_database_size(d.datname))            AS size,
    round(100.0 * pg_database_size(d.datname)
          / sum(pg_database_size(d.datname)) OVER (), 1)   AS pct_of_total,
    d.datallowconn                                         AS allows_connections
FROM pg_database d
WHERE has_database_privilege(d.datname, 'CONNECT')
ORDER BY pg_database_size(d.datname) DESC;
```

**How to read it**

- This is an inventory of the cluster. The first surprise is usually the number of databases: forgotten `_test`, `_old`, `_copy` databases are common on inherited servers.
- **`pct_of_total`**: shows which database deserves your attention first. The per-table checks (10–12) should be run there.
- **`allows_connections = false`** on a non-template database usually means someone disabled it deliberately, often before a planned drop that never happened.
- Size alone says nothing about health. Record it and compare on the next run: growth is more informative than the absolute number.
- `pg_database_size()` walks the data directory. On a cluster with many databases or many relations, this query takes noticeably longer than the others (about 10 seconds for 49 databases on the test server).

### 3. Check connection usage

**Question:** How close is the server to `max_connections`, and what are those connections doing?

```sql
SELECT
    count(*)                                                    AS client_connections,
    current_setting('max_connections')::int                     AS max_connections,
    current_setting('superuser_reserved_connections')::int      AS reserved_for_superuser,
    round(100.0 * count(*)
          / current_setting('max_connections')::int, 1)         AS pct_used,
    count(*) FILTER (WHERE state = 'active')                    AS active,
    count(*) FILTER (WHERE state = 'idle')                      AS idle,
    count(*) FILTER (WHERE state LIKE 'idle in transaction%')   AS idle_in_transaction,
    count(*) FILTER (WHERE wait_event_type = 'Lock')            AS waiting_on_lock,
    date_trunc('second', max(now() - backend_start))            AS oldest_connection
FROM pg_stat_activity
WHERE backend_type = 'client backend';

-- Drill-down: who holds the connections
SELECT datname, usename, application_name, client_addr, state, count(*) AS connections
FROM pg_stat_activity
WHERE backend_type = 'client backend'
GROUP BY datname, usename, application_name, client_addr, state
ORDER BY connections DESC
LIMIT 15;
```

**How to read it**

- **`pct_used`**: the margin left before new connections are refused. Ordinary users run out of slots at `max_connections - superuser_reserved_connections`, so the practical limit is lower than it looks. A pool that is configured to open its maximum size will legitimately sit at a constant high percentage. What matters is whether there is room for a spike.
- **Many `idle` connections and few `active` ones**: the usual pattern of application-side pools without a server-side pooler. The connections are not harmful in themselves, but each one costs memory and they consume the headroom.
- **`idle_in_transaction`**: sessions that opened a transaction and stopped sending commands. A few for a moment is normal. Persistent ones are a problem, and check 5 shows how old they are.
- **`waiting_on_lock` > 0**: go to check 6.
- **Drill-down**: shows which application, user or host holds the connections. This is the first thing to take to the application team.

### 4. Check replication health and lag

**Question:** Is there replication, is it keeping up, and are replication slots retaining WAL?

```sql
-- 4a. On a primary: connected standbys
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn)) AS replay_lag_size,
    write_lag,
    flush_lag,
    replay_lag,
    reply_time
FROM pg_stat_replication
WHERE NOT pg_is_in_recovery()
ORDER BY pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) DESC NULLS FIRST;

-- 4b. Replication slots and the WAL they retain
SELECT
    slot_name,
    slot_type,
    database,
    active,
    wal_status,
    pg_size_pretty(pg_wal_lsn_diff(
        CASE WHEN pg_is_in_recovery() THEN pg_last_wal_replay_lsn()
             ELSE pg_current_wal_lsn() END,
        restart_lsn))                                      AS retained_wal,
    age(xmin)                                              AS xmin_age,
    age(catalog_xmin)                                      AS catalog_xmin_age
FROM pg_replication_slots
ORDER BY pg_wal_lsn_diff(
        CASE WHEN pg_is_in_recovery() THEN pg_last_wal_replay_lsn()
             ELSE pg_current_wal_lsn() END,
        restart_lsn) DESC NULLS LAST;

-- 4c. On a standby: how far behind replay is
SELECT
    pg_last_wal_receive_lsn()                              AS received_lsn,
    pg_last_wal_replay_lsn()                               AS replayed_lsn,
    pg_size_pretty(pg_wal_lsn_diff(pg_last_wal_receive_lsn(),
                                   pg_last_wal_replay_lsn())) AS replay_backlog,
    date_trunc('second', now() - pg_last_xact_replay_timestamp()) AS last_replayed_xact_age
WHERE pg_is_in_recovery();
```

**How to read it**

- **No rows anywhere**: there is no streaming replication and there are no slots. That is a finding too. If the team believes a standby exists, that belief needs checking.
- **4a, `state`**: should be `streaming`. `catchup` means a standby is still catching up after a reconnect.
- **4a, `sync_state = sync`**: commits on the primary wait for that standby, so its lag becomes commit latency.
- **4a, `write_lag` / `flush_lag` / `replay_lag`**: times measured on recent WAL. They are `NULL` when the primary is idle, which is normal.
- **4a, `replay_lag_size`**: shows how far behind the standby is in bytes. It is the more stable signal.
- **4b**: on an inherited server this is the most important part of the check.
  - **An inactive slot (`active = false`) with growing `retained_wal`**: WAL from an abandoned consumer, such as a decommissioned replica, a stopped CDC or Debezium connector, or an old logical subscription. PostgreSQL keeps that WAL until the disk fills up.
  - **A non-null `xmin_age` or `catalog_xmin_age`**: the slot also holds back vacuum.
  - **`wal_status = lost`**: the slot has already been invalidated by `max_slot_wal_keep_size` and its consumer cannot resume.
- **4c, `last_replayed_xact_age`**: grows when the primary has no write traffic, so it is not lag by itself. Compare it with `replay_backlog`. A large backlog alongside a growing age is real replay lag.

---

## Part 2. Performance and resource bottlenecks

### 5. Find long-running queries

**Question:** Which queries and transactions have been running, or held open, longer than expected?

```sql
SELECT
    pid,
    usename,
    datname,
    application_name,
    client_addr,
    state,
    date_trunc('second', now() - xact_start)  AS transaction_age,
    date_trunc('second', now() - query_start) AS query_age,
    wait_event_type,
    wait_event,
    backend_xmin IS NOT NULL                  AS holds_xmin,
    left(regexp_replace(query, '\s+', ' ', 'g'), 120) AS query
FROM pg_stat_activity
WHERE backend_type = 'client backend'
  AND pid <> pg_backend_pid()
  AND state <> 'idle'
  AND now() - coalesce(xact_start, query_start) > interval '5 minutes'
ORDER BY coalesce(xact_start, query_start);
```

**How to read it**

- The threshold is a parameter, not a rule. Five minutes suits an OLTP system. On a reporting database, hour-long queries may be the job itself. Set it to what the application treats as abnormal.
- **`transaction_age` vs `query_age`**:
  - A long transaction with a short current query is an application that runs many statements inside one transaction, or forgets to commit.
  - When `state = 'idle in transaction'`, the `query` column shows the *last* statement, not one that is currently running.
- **`holds_xmin = true`**: the session holds a snapshot. As long as it stays open, vacuum cannot remove row versions that became dead after that snapshot was taken. That is why one forgotten session can explain the dead tuples you find in check 10.
- **`wait_event_type`**:
  - `Lock` means the query is blocked, so go to check 6.
  - `IO` means it is reading.
  - `Client` means PostgreSQL is waiting for the application to read the results or send the next command.
- Do not terminate sessions from this list right away. Identify the owner (`application_name`, `client_addr`) first. A long `pg_dump`, `CREATE INDEX CONCURRENTLY` or batch job may be intended.

### 6. Detect blocked queries and lock contention

**Question:** Who is waiting for a lock, who holds it, and which session is at the head of the chain?

```sql
SELECT
    blocked.pid                                              AS blocked_pid,
    blocked.usename                                          AS blocked_user,
    date_trunc('second', now() - blocked.query_start)        AS waiting_for,
    blocked.wait_event                                       AS lock_type,
    left(regexp_replace(blocked.query, '\s+', ' ', 'g'), 80) AS blocked_query,
    blocking.pid                                             AS blocking_pid,
    blocking.usename                                         AS blocking_user,
    blocking.state                                           AS blocking_state,
    date_trunc('second', now() - blocking.xact_start)        AS blocking_xact_age,
    cardinality(pg_blocking_pids(blocking.pid)) = 0          AS is_root_blocker,
    left(regexp_replace(blocking.query, '\s+', ' ', 'g'), 80) AS blocking_query
FROM pg_stat_activity AS blocked
CROSS JOIN LATERAL unnest(pg_blocking_pids(blocked.pid)) AS b(pid)
JOIN pg_stat_activity AS blocking ON blocking.pid = b.pid
ORDER BY waiting_for DESC, blocked.pid;
```

**Sample output** from the test server. One session holds an advisory lock and two sessions queue behind it:

```
 blocked_pid | waiting_for | lock_type | blocking_pid | blocking_state | blocking_xact_age | is_root_blocker
-------------+-------------+-----------+--------------+----------------+-------------------+----------------
       46548 | 00:00:08    | advisory  |        22388 | active         | 00:00:10          | t
       46548 | 00:00:08    | advisory  |        46724 | active         | 00:00:08          | f
       46724 | 00:00:08    | advisory  |        22388 | active         | 00:00:10          | t
```

**How to read it**

- `pg_blocking_pids()` returns both the session that holds a conflicting lock and the sessions queued ahead of you for the same lock. That is why pid 46548 is "blocked" by two pids.
- **`is_root_blocker = true`**: marks the session that is not waiting on anything itself. Fixing that one session clears the whole chain. The rest are victims.
- **A root blocker in `idle in transaction`**: the classic case. The application took a lock, then stopped talking to the database.
- **`lock_type`**:
  - `relation` (table-level) contention often comes from DDL, such as `ALTER TABLE` waiting behind a long read and then blocking every new query.
  - `transactionid` and `tuple` mean row-level contention between writers.
- An empty result is the expected state. Lock waits are transient, so a single run can miss them. If check 7 shows deadlocks, or users complain about stalls, enable `log_lock_waits = on` so that waits longer than `deadlock_timeout` are logged.

### 7. Check transaction failures and deadlocks

**Question:** How often do transactions roll back, deadlock or end abnormally, and are queries spilling to disk?

```sql
SELECT
    datname                                                AS database,
    xact_commit,
    xact_rollback,
    round(100.0 * xact_rollback
          / nullif(xact_commit + xact_rollback, 0), 2)     AS rollback_pct,
    deadlocks,
    conflicts                                              AS standby_conflicts,
    sessions_abandoned,
    sessions_fatal,
    sessions_killed,
    temp_files,
    pg_size_pretty(temp_bytes)                             AS temp_written,
    checksum_failures,
    stats_reset
FROM pg_stat_database
WHERE datname IS NOT NULL
  AND xact_commit + xact_rollback > 0
ORDER BY deadlocks DESC, xact_rollback DESC;
```

**How to read it**

- **`rollback_pct`**: depends on the application. Some frameworks roll back read-only transactions by design, and retry-on-conflict logic produces rollbacks that are expected. A sudden change between two runs tells you more than the absolute level.
- **`deadlocks`**: any non-zero value is worth looking into. The server log names the statements involved. Deadlocks almost always come from transactions that touch the same rows in different orders.
- **`sessions_abandoned`**: clients that disconnected without closing the session, such as dropped networks or killed application processes.
- **`sessions_fatal`**: sessions ended by an error.
- **`sessions_killed`**: sessions terminated by an operator or by a timeout.
- **`standby_conflicts`**: queries cancelled on a standby because replay needed to remove row versions they were still reading. On a primary it is always zero.
- **`temp_files` / `temp_written`**: sorts and hashes that did not fit in `work_mem`. Large values point to specific statements, and check 9 shows which ones through `temp_blks_written`.
- **`checksum_failures` > 0**: data corruption has been detected. Treat it as urgent. A `NULL` value means data checksums are not enabled.
- **`stats_reset`**: `NULL` means the counters have been collecting since the cluster was initialized, or since the last crash.

### 8. Check the shared buffer cache hit ratio

**Question:** What share of page reads is served from PostgreSQL's own buffer cache?

```sql
SELECT
    datname                                                AS database,
    blks_hit,
    blks_read,
    round(100.0 * blks_hit / nullif(blks_hit + blks_read, 0), 2) AS cache_hit_pct,
    stats_reset
FROM pg_stat_database
WHERE datname IS NOT NULL
  AND blks_hit + blks_read > 0
ORDER BY blks_read DESC;
```

**How to read it**

- **`blks_read`**: counts reads that missed `shared_buffers`, not reads from disk. Many of them are served from the operating system's page cache, which this ratio cannot see. A "low" ratio does not prove the server is I/O-bound.
- **Typical values**:
  - An OLTP database whose working set fits in memory usually sits in the high nineties.
  - Analytics workloads, large sequential scans and freshly restarted servers have lower values for legitimate reasons.
- **Lifetime average**: the ratio covers the whole period since `stats_reset`, so it hides recent changes. Compare two runs to see the current rate.
- **Using it**: treat the ratio as a prompt to look, not a diagnosis. When it is lower than expected, check 9 shows which statements do the reads: look for a low `hit_pct` together with a large `total_sec`. With `track_io_timing = on`, `pg_stat_statements` also records how long those reads took.

### 9. Find the most expensive queries

**Question:** Which statements account for most of the server's execution time?

This check is an addition to the original list. It is the most direct answer to "what is the database busy with", and it puts checks 7 and 8 in context. It requires the `pg_stat_statements` extension.

```sql
-- Is the extension installed in this database? No row means it is not.
SELECT extname, extversion
FROM pg_extension
WHERE extname = 'pg_stat_statements';

SELECT
    d.datname                                              AS database,
    r.rolname                                              AS role,
    s.calls,
    round(s.total_exec_time::numeric / 1000, 1)            AS total_sec,
    round(s.mean_exec_time::numeric, 2)                    AS mean_ms,
    round((100 * s.total_exec_time
          / sum(s.total_exec_time) OVER ())::numeric, 1)   AS pct_of_total,
    s.rows,
    round(100.0 * s.shared_blks_hit
          / nullif(s.shared_blks_hit + s.shared_blks_read, 0), 1) AS hit_pct,
    s.temp_blks_written,
    left(regexp_replace(s.query, '\s+', ' ', 'g'), 100)    AS query
FROM pg_stat_statements AS s
JOIN pg_database AS d ON d.oid = s.dbid
JOIN pg_roles    AS r ON r.oid = s.userid
ORDER BY s.total_exec_time DESC
LIMIT 15;
```

**How to read it**

- **Sorting by `total_exec_time`**: answers "where does the time go". A 2 ms query called 10 million times usually matters more than one 30-second report. To find the slowest individual statements instead, sort by `mean_exec_time`.
- **`pct_of_total`**: shows concentration. Often the top three to five statements account for most of the load, and those are where tuning effort pays off.
- **`hit_pct`**: a low value marks the statements behind a disappointing cache ratio in check 8.
- **`temp_blks_written` > 0**: marks the statements behind the temp files in check 7.
- **`rows` / `calls`**: a large ratio points to queries that return far more data than the application probably needs.
- **The view itself**:
  - It is cluster-wide: it covers every database.
  - Query text is normalized, with constants replaced by `$1`, `$2` and so on.
  - It accumulates since the last `pg_stat_statements_reset()`.
- **If the extension is missing**: the first query returns no rows and the second fails. To enable the extension:
  1. Add `pg_stat_statements` to `shared_preload_libraries`.
  2. Restart the server.
  3. Run `CREATE EXTENSION pg_stat_statements;` in the database.

  Because it requires a restart, check 9 is placed at the end of the script, so a missing extension does not interrupt the other checks.

---

## Part 3. Table and index health

### 10. Check table activity and dead tuples

**Question:** Which tables carry the most dead row versions, and is autovacuum keeping up with them?

```sql
SELECT
    t.schemaname || '.' || t.relname                       AS table_name,
    pg_size_pretty(pg_total_relation_size(t.relid))        AS total_size,
    t.n_live_tup,
    t.n_dead_tup,
    round(100.0 * t.n_dead_tup
          / nullif(t.n_live_tup + t.n_dead_tup, 0), 1)     AS dead_pct,
    t.n_dead_tup > current_setting('autovacuum_vacuum_threshold')::bigint
                 + current_setting('autovacuum_vacuum_scale_factor')::float8
                   * c.reltuples                           AS past_autovacuum_trigger,
    t.n_mod_since_analyze,
    t.seq_scan,
    t.idx_scan,
    t.n_tup_ins + t.n_tup_upd + t.n_tup_del                AS rows_written,
    greatest(t.last_vacuum, t.last_autovacuum)::timestamp(0)   AS last_vacuum,
    greatest(t.last_analyze, t.last_autoanalyze)::timestamp(0) AS last_analyze,
    t.autovacuum_count
FROM pg_stat_user_tables AS t
JOIN pg_class AS c ON c.oid = t.relid
ORDER BY t.n_dead_tup DESC
LIMIT 20;
```

**How to read it**

- **Dead tuples are normal**. Every `UPDATE` and `DELETE` creates them, and vacuum removes them. The question is whether they are being cleaned up.
- **`past_autovacuum_trigger = true`**: autovacuum should already have processed this table.
  - On a busy table, autovacuum may simply not have reached it yet.
  - If the flag stays true across runs and `last_vacuum` is old, autovacuum is either falling behind (too few workers, cost limits too low) or unable to remove the rows because something holds an old snapshot: see checks 4b and 5.
  - The query uses the global settings. Tables with per-table `autovacuum_*` storage parameters have their own thresholds.
- **`last_vacuum` / `last_analyze` = `NULL`**: on a table with real write activity, the table has never been processed since statistics were reset. A table that is never analyzed has stale planner statistics, which often explains bad plans. `n_mod_since_analyze` shows how much has changed since the last analyze.
- **`seq_scan` large and `idx_scan` small**: on a big table, this usually means a missing index. On a small lookup table it is normal.
- **Estimates**: `n_live_tup` and `n_dead_tup` are estimates maintained by the statistics system, not exact counts. A precise bloat measurement needs the `pgstattuple` extension.

### 11. Check transaction ID wraparound risk

**Question:** How close is each database, and each table in the current database, to forced anti-wraparound vacuum or to wraparound itself?

This check is an addition to the original list. It is rare, but on a neglected server it is the one finding that can stop all writes.

```sql
-- 11a. Per database
SELECT
    datname                                                AS database,
    age(datfrozenxid)                                      AS xid_age,
    round(100.0 * age(datfrozenxid)
          / current_setting('autovacuum_freeze_max_age')::int, 1) AS pct_of_freeze_max_age,
    round(100.0 * age(datfrozenxid) / 2147483647, 1)       AS pct_to_wraparound,
    mxid_age(datminmxid)                                   AS multixact_age
FROM pg_database
ORDER BY age(datfrozenxid) DESC;

-- 11b. Oldest tables in the current database
SELECT
    c.oid::regclass                                        AS table_name,
    age(c.relfrozenxid)                                    AS xid_age,
    mxid_age(c.relminmxid)                                 AS multixact_age,
    pg_size_pretty(pg_total_relation_size(c.oid))          AS total_size
FROM pg_class AS c
WHERE c.relkind IN ('r', 'm', 't')
ORDER BY age(c.relfrozenxid) DESC
LIMIT 10;
```

**How to read it**

- PostgreSQL transaction IDs are 32-bit. When the age of the oldest unfrozen row approaches about 2.1 billion, the server stops accepting new transactions to protect data. Freezing prevents that.
- **`pct_of_freeze_max_age` below 100**: normal. At 100, autovacuum starts aggressive anti-wraparound vacuums on the affected tables, which run even with autovacuum disabled. Those vacuums are I/O-heavy but expected.
- **`pct_of_freeze_max_age` well beyond 100 and still rising**: freezing is not completing. The usual causes:
  - A long-running transaction (check 5).
  - An abandoned replication slot (check 4b).
  - An orphaned prepared transaction (`SELECT * FROM pg_prepared_xacts`).
  - Autovacuum that is disabled or starved of resources.
- **`pct_to_wraparound`**: the remaining safety margin. Anything that moves it significantly between runs needs immediate attention.
- **11b**: shows which tables hold the database's age back. Usually one or two large, rarely vacuumed tables. `pg_toast.*` entries belong to the TOAST storage of a regular table and are vacuumed together with it.
- **`multixact_age`**: tracks a second, separate counter used for row locks shared by several transactions, governed by `autovacuum_multixact_freeze_max_age`. Read it the same way.

### 12. Identify potentially unused indexes

**Question:** Which indexes have never been used for a scan and only cost write overhead and disk space?

```sql
SELECT
    s.schemaname || '.' || s.relname                       AS table_name,
    s.indexrelname                                         AS index_name,
    pg_size_pretty(pg_relation_size(s.indexrelid))         AS index_size,
    s.idx_scan,
    t.seq_scan + coalesce(t.idx_scan, 0)                   AS table_scans,
    pg_get_indexdef(s.indexrelid)                          AS definition
FROM pg_stat_user_indexes AS s
JOIN pg_index            AS i ON i.indexrelid = s.indexrelid
JOIN pg_stat_user_tables AS t ON t.relid = s.relid
WHERE s.idx_scan = 0
  AND NOT i.indisunique
  AND NOT i.indisprimary
  AND i.indisvalid
  AND NOT EXISTS (SELECT 1 FROM pg_constraint AS c WHERE c.conindid = s.indexrelid)
ORDER BY pg_relation_size(s.indexrelid) DESC
LIMIT 20;

SELECT stats_reset AS index_stats_collected_since
FROM pg_stat_database
WHERE datname = current_database();
```

**How to read it**

- **What is excluded**: primary keys, unique indexes and indexes that back a constraint. They enforce correctness even if no query ever reads them. Invalid indexes left by a failed `CREATE INDEX CONCURRENTLY` are excluded too, but they deserve a separate look, because they cost writes without serving reads.
- **Treat the list as candidates, not a drop list.** An index can show `idx_scan = 0` and still be needed:
  - **The collection window is short.** `index_stats_collected_since` shows where the counters start. A month-end or year-end report may not have run yet.
  - **The index is used on a standby.** Usage statistics are kept per server. A replica that serves read traffic counts its own scans, so run this check there too.
  - **The index supports a foreign key.** An index on the referencing column is used when rows in the parent table are deleted or updated. If that rarely happens, the counter stays at zero, but dropping the index turns each such operation into a sequential scan of the child table.
  - **The index is new.** A recently created index has not had time to collect scans.
- **`table_scans = 0`**: the table itself is not being read, which is a different finding. The table may be obsolete.
- **Larger indexes matter more.** The query sorts by `index_size` because large unused indexes slow every write and enlarge every backup.
- To drop an index safely, use `DROP INDEX CONCURRENTLY` and keep the definition from the `definition` column so you can recreate it.

---

## Suggested order of investigation

Not every finding is equally urgent. When the results are in front of you, work through them in this order.

| Priority | What to look for | Checks |
|---|---|---|
| **Act now** (risk to availability or data) | `checksum_failures` > 0 | 7 |
| | `pct_of_freeze_max_age` well above 100 and rising | 11 |
| | Inactive replication slot with large or growing `retained_wal` | 4b |
| | Connections close to the usable limit | 3 |
| | Root blocker holding a queue of sessions, especially `idle in transaction` | 6, 5 |
| **This week** (operational problems in progress) | Transactions open for hours with `holds_xmin = true` | 5 |
| | Standby lag when that standby is the failover target | 4a, 4c |
| | Recurring deadlocks or a growing number of fatal or killed sessions | 7 |
| | Large tables past the autovacuum trigger, or never vacuumed or analyzed | 10 |
| | Unexpected database growth between runs | 2 |
| **Optimization backlog** | Statements dominating `pct_of_total` | 9 |
| | Lower-than-expected cache hit ratio, read together with statement `hit_pct` | 8, 9 |
| | Large unused indexes, after checking standbys and the collection window | 12 |
| | Settings left at defaults, `pending_restart`, missing `pg_stat_statements` | 1 |

### Reading results in context

- **Check how long the counters have been collecting.** Look at `uptime` (check 1) and `stats_reset` (checks 7, 8, 12). Ratios computed over two days and over two years mean different things.
- **Compare two runs.** Cumulative counters show history, and the difference between two runs shows the present. Run the script, wait an hour under normal load, run it again and compare deadlocks, rollbacks, temp files, `blks_read` and `total_exec_time`.
- **Look for connections between checks.** The checks often describe one cause from several sides. A single forgotten `idle in transaction` session (check 5) can explain:
  - dead tuples that vacuum does not remove (check 10)
  - a rising transaction ID age (check 11)
  - a lock queue (check 6)

  Fix the cause, not the symptoms.
- **Know the workload before judging a number.** A 90% cache hit ratio, 5% rollbacks or `seq_scan` dominating can be normal for one workload and a problem for another. Ask what the database is for before you decide what is wrong.

---

## Version notes

| Feature used | Available since | Note |
|---|---|---|
| `pg_stat_statements.total_exec_time`, `mean_exec_time` | 13 | Older versions use `total_time` and `mean_time`. |
| `pg_replication_slots.wal_status` | 13 | |
| `pg_stat_database.sessions_*` | 14 | Remove these columns from check 7 to run it on PostgreSQL 13. |
| `pg_stat_user_indexes.last_idx_scan`, `pg_stat_user_tables.last_seq_scan` | 16 | Optional for check 12: shows *when* an index was last used, not only whether it was used. |
| `pg_stat_statements.stats_since` | 17 | Shows the start of the collection window for each individual statement. |

The script does not use `pg_stat_bgwriter`, so the PostgreSQL 17 move of checkpoint counters to `pg_stat_checkpointer` does not affect it.
