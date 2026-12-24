-- =============================================================================
-- PostgreSQL Health Check in Twelve Queries
-- Read-only. Requires PostgreSQL 14+; run as a superuser or a member of
-- pg_monitor to see every session and statement.
--
-- Plain SQL: runs in dbForge Studio for PostgreSQL or any other SQL client.
-- Each SELECT returns its own result set.
--
-- Checks 10, 11b and 12 cover only the database the connection is using;
-- switch the database and re-run them to check another one.
-- Check 9 needs pg_stat_statements and is placed last: if the extension is
-- missing, only that statement fails and everything else has already run.
-- =============================================================================

-- Safety limits for this session; reset before check 9.
SET statement_timeout = '60s';
SET lock_timeout = '5s';

-- -----------------------------------------------------------------------------
-- 1. Server availability, version and key settings
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 2. Database sizes
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 3. Connection usage
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 4. Replication health and lag
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 5. Long-running queries and transactions
-- -----------------------------------------------------------------------------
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
  AND now() - coalesce(xact_start, query_start) > interval '5 minutes'  -- threshold
ORDER BY coalesce(xact_start, query_start);

-- -----------------------------------------------------------------------------
-- 6. Blocked queries and lock contention
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 7. Transaction failures, deadlocks and temp spills
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 8. Shared buffer cache hit ratio
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 10. Table activity, dead tuples and vacuum/analyze history
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 11. Transaction ID wraparound risk
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 12. Potentially unused indexes
-- -----------------------------------------------------------------------------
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

RESET statement_timeout;
RESET lock_timeout;

-- -----------------------------------------------------------------------------
-- 9. Top statements by total execution time (requires pg_stat_statements)
-- -----------------------------------------------------------------------------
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
