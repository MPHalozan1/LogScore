-- ============================================================================
-- Table: delavci_redarji (1:N Competition Workers & Stewards)
-- File: database/tables/07_delavci_redarji.sql
-- Relationships:
--   - Child (N:1) -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS delavci_redarji (
    -- Unique worker/steward identifier
    id TEXT PRIMARY KEY,

    -- Owning competition ID
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,

    -- Worker full name and assigned station/role note
    ime TEXT NOT NULL,
    vloga_pripis TEXT NOT NULL DEFAULT ''
);
