-- ============================================================================
-- Table: sodnik_profil (Judge Identity & Reusable Compact Vector Signature)
-- File: database/tables/02_sodnik_profil.sql
-- Relationships:
--   - Parent (1:N) -> meritveni_zapisniki(sodnik_id) (ON DELETE SET NULL)
-- ============================================================================

CREATE TABLE IF NOT EXISTS sodnik_profil (
    -- Unique judge identifier (e.g. 'sod_...')
    sodnik_id TEXT PRIMARY KEY,

    -- Judge name, ZGS unit / Strojni krog, and role
    ime TEXT NOT NULL DEFAULT '',
    priimek TEXT NOT NULL DEFAULT '',
    enota TEXT NOT NULL DEFAULT '',
    vloga TEXT NOT NULL DEFAULT 'Vodja discipline',

    -- JSON array of assigned canonical discipline IDs
    dodeljene_discipline_json TEXT NOT NULL DEFAULT '["obr_letve","komb_rez","prec_rez","zasek","klescenje","balon"]',

    -- Compact vector JSON (<1 KB) auto-reused across all signed sheets
    podpis_sodnika TEXT NOT NULL DEFAULT '',

    -- ISO-8601 timestamp of last profile edit or QR import
    updated_at TEXT NOT NULL
);
