-- ============================================================================
-- Table: tekmovanja (Root Competition Aggregate)
-- File: database/tables/01_tekmovanja.sql
-- Relationships:
--   - Parent (1:1)  -> konfiguracije_tekmovanj (ON DELETE CASCADE)
--   - Parent (1:N)  -> tekmovalci (ON DELETE CASCADE)
--   - Parent (1:N)  -> sodniki_zgs (ON DELETE CASCADE)
--   - Parent (1:N)  -> delavci_redarji (ON DELETE CASCADE)
--   - Parent (1:N)  -> zapisniki_disciplin (ON DELETE CASCADE)
--   - Parent (1:N)  -> prejeti_zapisniki_uuid (ON DELETE CASCADE)
--   - Parent (1:N)  -> prva_pomoc_zapisniki (ON DELETE CASCADE)
--   - Parent (1:N)  -> dnevnik_sprememb (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS tekmovanja (
    -- Unique competition identifier (millisecond timestamp string or UUID)
    id TEXT PRIMARY KEY,

    -- ISO-8601 competition date (used for sorting and minor-age checks)
    datum TEXT NOT NULL,

    -- 1 if competition is archived (>180 days auto-archive or manual archive), else 0
    is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),

    -- Full serialized Tekmovanje JSON snapshot for rapid aggregate hydration
    payload_json TEXT NOT NULL,

    -- ISO-8601 timestamp of the last persistence write
    updated_at TEXT NOT NULL
);
