-- ============================================================================
-- Table: dnevnik_sprememb (1:N Competition Audit & Change Log)
-- File: database/tables/11_dnevnik_sprememb.sql
-- Relationships:
--   - Child (N:1) -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS dnevnik_sprememb (
    -- Auto-incremented log sequence ID
    id INTEGER PRIMARY KEY AUTOINCREMENT,

    -- Owning competition ID
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,

    -- ISO-8601 timestamp of the logged event
    cas TEXT NOT NULL,

    -- Human-readable audit message (e.g. chain-drop forfeiture, First Aid update)
    sporocilo TEXT NOT NULL,

    -- Severity flags
    is_error INTEGER NOT NULL DEFAULT 0 CHECK (is_error IN (0, 1)),
    is_warning INTEGER NOT NULL DEFAULT 0 CHECK (is_warning IN (0, 1))
);
