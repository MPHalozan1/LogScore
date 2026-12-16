-- ============================================================================
-- Table: meritve_postavke (1:N Tabular Measurement & Penalty Line Items)
-- File: database/tables/07_meritve_postavke.sql
-- Relationships:
--   - Child (N:1) -> meritveni_zapisniki(id_zapisnika) via zapisnik_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS meritve_postavke (
    -- Auto-incremented row ID
    id INTEGER PRIMARY KEY AUTOINCREMENT,

    -- Owning scoring sheet ID
    zapisnik_id TEXT NOT NULL
        REFERENCES meritveni_zapisniki(id_zapisnika) ON DELETE CASCADE,

    -- Display ordering within the Zapisnik table
    vrstni_red INTEGER NOT NULL DEFAULT 0,

    -- Zapisnik line metadata (matching MeritevPostavka)
    zaporedna_st TEXT NOT NULL,
    naziv TEXT NOT NULL,
    enota TEXT NOT NULL,
    rezultat_opis TEXT NOT NULL,
    tocke_plus INTEGER,
    tocke_minus INTEGER,
    opomba TEXT NOT NULL DEFAULT ''
);
