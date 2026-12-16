-- ============================================================================
-- Table: sodniki_zgs (1:N Official ZGS Judges Registered per Competition)
-- File: database/tables/06_sodniki_zgs.sql
-- Relationships:
--   - Child (N:1) -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS sodniki_zgs (
    -- Unique judge identifier (e.g. 'sod_...')
    sodnik_id TEXT PRIMARY KEY,

    -- Owning competition ID
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,

    -- Judge name, unit (OE / Strojni krog), and role
    ime TEXT NOT NULL,
    priimek TEXT NOT NULL,
    enota TEXT NOT NULL DEFAULT 'ZGS',
    vloga TEXT NOT NULL DEFAULT 'Vodja discipline',

    -- JSON array of assigned canonical discipline IDs
    discipline_json TEXT NOT NULL DEFAULT '[]',

    -- Compact vector JSON (<1 KB) or legacy Base64 PNG signature
    podpis_sodnika TEXT NOT NULL DEFAULT '',

    -- Last observed LAN/Hotspot IPv4 address and ping timestamp
    ip_naslov TEXT NOT NULL DEFAULT '',
    zadnji_ping TEXT
);
