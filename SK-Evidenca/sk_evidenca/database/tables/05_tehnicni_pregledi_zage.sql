-- ============================================================================
-- Table: tehnicni_pregledi_zage (1:1 20-Point Preglednica 2 Saw Inspection)
-- File: database/tables/05_tehnicni_pregledi_zage.sql
-- Relationships:
--   - Child (1:1) -> tekmovalci(id) via tekmovalec_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS tehnicni_pregledi_zage (
    -- Shared primary & foreign key linking 1:1 to the inspected competitor
    tekmovalec_id TEXT PRIMARY KEY
        REFERENCES tekmovalci(id) ON DELETE CASCADE,

    -- Chainsaw displacement group: 1 (<=55 cm3) or 2 (>=56 cm3)
    skupina_zage INTEGER NOT NULL DEFAULT 2 CHECK (skupina_zage IN (1, 2)),

    -- Saw make/model description
    model_zage TEXT NOT NULL DEFAULT '',

    -- Bar fastening nut count (1 or 2) governing Discipline I scoring curve
    stevilo_matic INTEGER NOT NULL DEFAULT 2 CHECK (stevilo_matic IN (1, 2)),

    -- Mandatory personal First Aid kit possession flag (start gate)
    ima_prvo_pomoc INTEGER NOT NULL DEFAULT 0 CHECK (ima_prvo_pomoc IN (0, 1)),

    -- JSON array of 20 booleans matching kPreglednica2Tocke
    tocke_pregleda_json TEXT NOT NULL,

    -- Count of passed checklist items (0..20)
    stevilo_ok_tock INTEGER NOT NULL DEFAULT 0 CHECK (stevilo_ok_tock BETWEEN 0 AND 20),

    -- 1 iff ima_prvo_pomoc = 1 AND stevilo_ok_tock = 20
    tehnicno_brezhiben INTEGER NOT NULL DEFAULT 0 CHECK (tehnicno_brezhiben IN (0, 1)),

    -- Inspector metadata & timestamp
    pregledovalec TEXT NOT NULL DEFAULT '',
    cas_pregleda TEXT,
    opomba TEXT NOT NULL DEFAULT ''
);
