-- ============================================================================
-- Table: tekmovalci (1:N Competitors per Competition)
-- File: database/tables/04_tekmovalci.sql
-- Relationships:
--   - Child (N:1)   -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
--   - Parent (1:1)  -> tehnicni_pregledi_zage (ON DELETE CASCADE)
--   - Parent (1:N)  -> zapisniki_disciplin (ON DELETE CASCADE)
--   - Parent (1:N)  -> prejeti_zapisniki_uuid (ON DELETE CASCADE)
--   - Parent (1:N)  -> prva_pomoc_zapisniki (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS tekmovalci (
    -- Unique competitor ID (e.g. 'tek-...' or 'srv_...')
    id TEXT PRIMARY KEY,

    -- Owning competition ID
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,

    -- Draw / starting bib number within the competition
    startna_st INTEGER NOT NULL DEFAULT 0,

    -- Personal & team registration details
    ime TEXT NOT NULL,
    priimek TEXT NOT NULL,
    ekipa TEXT NOT NULL DEFAULT '',
    kategorija TEXT NOT NULL DEFAULT 'domaciClan',
    datum_rojstva TEXT,
    email TEXT NOT NULL DEFAULT '',
    ice_telefon TEXT NOT NULL DEFAULT '',

    -- Identity verification metadata
    vrsta_dokumenta TEXT NOT NULL DEFAULT 'osebnaIzkaznica',
    stevilka_dokumenta TEXT NOT NULL DEFAULT '',
    identiteta_preverjena INTEGER NOT NULL DEFAULT 0 CHECK (identiteta_preverjena IN (0, 1)),
    ime_popisovalca TEXT NOT NULL DEFAULT '',
    cas_preverjanja_identitete TEXT,

    -- Minor (<18) legal guardian consent & compact vector/PNG signature
    soglasje_zastopnika INTEGER NOT NULL DEFAULT 0 CHECK (soglasje_zastopnika IN (0, 1)),
    ime_zastopnika TEXT NOT NULL DEFAULT '',
    podpis_zastopnika TEXT NOT NULL DEFAULT '',

    -- Digital liability declaration & start-gate block flag
    izjava_podpisana INTEGER NOT NULL DEFAULT 0 CHECK (izjava_podpisana IN (0, 1)),
    podpis_izjave TEXT NOT NULL DEFAULT '',
    cas_podpisa_izjave TEXT,
    blokiran_nastop INTEGER NOT NULL DEFAULT 0 CHECK (blokiran_nastop IN (0, 1)),

    -- Official scores across Disciplines I–VI
    obr_letve INTEGER NOT NULL DEFAULT 0,
    komb_rez INTEGER NOT NULL DEFAULT 0,
    prec_rez INTEGER NOT NULL DEFAULT 0,
    zasek INTEGER NOT NULL DEFAULT 0,
    klescenje INTEGER NOT NULL DEFAULT 0,
    balon INTEGER NOT NULL DEFAULT 0,

    -- Official measured times (seconds) across Disciplines I–VI
    cas_obr_letve REAL NOT NULL DEFAULT 0.0,
    cas_komb_rez REAL NOT NULL DEFAULT 0.0,
    cas_prec_rez REAL NOT NULL DEFAULT 0.0,
    cas_zasek REAL NOT NULL DEFAULT 0.0,
    cas_klescenje REAL NOT NULL DEFAULT 0.0,
    cas_balon REAL NOT NULL DEFAULT 0.0,

    -- Exhibition log-weight estimation (kg, nullable)
    ocena_teze_hloda_kg REAL,

    -- Cross-discipline chain/nut drop forfeiture flag (zeroes obr_letve)
    izgubljeno_obracanje_letve INTEGER NOT NULL DEFAULT 0 CHECK (izgubljeno_obracanje_letve IN (0, 1)),
    razlog_izgube_obr_letve TEXT NOT NULL DEFAULT ''
);
