-- ============================================================================
-- Table: predloge_pravil (Reusable Competition Rule Templates)
-- File: database/tables/03_predloge_pravil.sql
-- Relationships:
--   - Standalone lookup/preset store (no FK to individual competitions)
-- ============================================================================

CREATE TABLE IF NOT EXISTS predloge_pravil (
    -- Unique template identifier
    id TEXT PRIMARY KEY,

    -- Human-readable preset name shown in ZavihekKonfiguracija & NovaTekmaZaslon
    ime_predloge TEXT NOT NULL DEFAULT '',

    -- Full serialized PredlogaPravil JSON payload
    payload_json TEXT NOT NULL
);
