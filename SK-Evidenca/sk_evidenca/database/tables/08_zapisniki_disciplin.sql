-- ============================================================================
-- Table: zapisniki_disciplin (1:N Official Signed Discipline Sheets I–VI)
-- File: database/tables/08_zapisniki_disciplin.sql
-- Relationships:
--   - Child (N:1) -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
--   - Child (N:1) -> tekmovalci(id) via tekmovalec_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS zapisniki_disciplin (
    -- Composite deterministic key '<tekmovanje_id>_<tekmovalec_id>_<disciplina_id>'
    id TEXT PRIMARY KEY,

    -- Owning competition and competitor
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci(id) ON DELETE CASCADE,

    -- Canonical discipline ID ('obr_letve', 'komb_rez', 'prec_rez', 'zasek', 'klescenje', 'balon')
    disciplina_id TEXT NOT NULL,

    -- Optional RFC-4122 client_uuid from ZGS-Sodnik Wi-Fi Burst (NULL for manual desktop entries)
    client_uuid TEXT UNIQUE,

    -- Official points and measured time
    tocke INTEGER NOT NULL DEFAULT 0,
    cas REAL NOT NULL DEFAULT 0.0,
    stoparica1 REAL,
    stoparica2 REAL,

    -- JSON measurements map and Preglednica 1 penalty list
    meritve_json TEXT NOT NULL DEFAULT '{}',
    kazenske_tocke_json TEXT NOT NULL DEFAULT '[]',

    -- Gross positive points and total deductions
    skupaj_plus INTEGER NOT NULL DEFAULT 0,
    skupaj_minus INTEGER NOT NULL DEFAULT 0,

    -- Cross-discipline forfeiture & formal appeal flags
    izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),
    pritozba INTEGER NOT NULL DEFAULT 0 CHECK (pritozba IN (0, 1)),
    opomba TEXT NOT NULL DEFAULT '',

    -- Digital signatures (compact vector JSON <1 KB or legacy PNG Base64)
    podpis_tekmovalca TEXT NOT NULL DEFAULT '',
    podpis_sodnika TEXT NOT NULL DEFAULT '',

    -- Signing judge snapshot
    sodnik_ime TEXT NOT NULL DEFAULT '',
    sodnik_priimek TEXT NOT NULL DEFAULT '',
    sodnik_enota TEXT NOT NULL DEFAULT '',
    sodnik_vloga TEXT NOT NULL DEFAULT '',

    -- ISO-8601 timestamp when sheet was finalized
    cas_zakljucka TEXT NOT NULL,

    -- At most one active sheet per competitor per discipline in a competition
    UNIQUE (tekmovanje_id, tekmovalec_id, disciplina_id)
);
