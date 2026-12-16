-- ============================================================================
-- ZGS-Sodnik SQLite 3 Runtime PRAGMAs
-- File: database/00_init_pragmas.sql
-- Purpose: Configures Write-Ahead Logging (WAL), lock timeout, durability,
--          and referential integrity for offline field scoring storage.
-- ============================================================================

-- Enable WAL mode for safe concurrent reads and offline queue updates.
PRAGMA journal_mode = WAL;

-- Wait up to 5000 ms if an offline write overlaps with UI refresh.
PRAGMA busy_timeout = 5000;

-- Balance flash durability and low-latency saves on mobile storage.
PRAGMA synchronous = NORMAL;

-- Enforce all FOREIGN KEY constraints and ON DELETE CASCADE / SET NULL actions.
PRAGMA foreign_keys = ON;
