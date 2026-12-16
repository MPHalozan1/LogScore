-- ============================================================================
-- SK-Evidenca SQLite 3 Runtime PRAGMAs
-- File: database/00_init_pragmas.sql
-- Purpose: Configures Write-Ahead Logging (WAL), lock timeout, durability,
--          and referential integrity before any table DDL or DML executes.
-- ============================================================================

-- Enable Write-Ahead Logging so concurrent Wi-Fi Burst HTTP writes and
-- Live TV / UI reads proceed without SQLITE_BUSY locking errors.
PRAGMA journal_mode = WAL;

-- Wait up to 5000 ms on transient write contention before raising SQLITE_BUSY.
PRAGMA busy_timeout = 5000;

-- Balance crash safety and fast burst commit throughput in WAL mode.
PRAGMA synchronous = NORMAL;

-- Enforce all FOREIGN KEY constraints and ON DELETE CASCADE / SET NULL actions.
PRAGMA foreign_keys = ON;
