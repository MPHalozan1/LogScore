-- ============================================================================
-- Table: tekmovalci_predpomnilnik (Offline Cached Competitor Roster)
-- File: database/tables/05_tekmovalci_predpomnilnik.sql
-- Relationships:
--   - Parent (1:N) -> meritveni_zapisniki(tekmovalec_id) (ON DELETE CASCADE)
--   - Parent (1:N) -> cakalna_vrsta_burst(tekmovalec_id) (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS tekmovalci_predpomnilnik (
    -- Competitor ID synced from SK-Evidenca
    id TEXT PRIMARY KEY,

    -- Starting bib number & identity
    startna_st INTEGER NOT NULL,
    ime TEXT NOT NULL,
    priimek TEXT NOT NULL,
    ekipa TEXT NOT NULL DEFAULT '',
    kategorija TEXT NOT NULL DEFAULT '',

    -- Chainsaw parameters governing Discipline I & II/III formulas
    stevilo_matic INTEGER NOT NULL DEFAULT 2 CHECK (stevilo_matic IN (1, 2)),
    skupina_zage INTEGER NOT NULL DEFAULT 2 CHECK (skupina_zage IN (1, 2)),

    -- Compliance & safety gates
    ima_prvo_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (ima_prvo_pomoc IN (0, 1)),
    izjava_podpisana INTEGER NOT NULL DEFAULT 1 CHECK (izjava_podpisana IN (0, 1)),
    tehnicno_brezhiben INTEGER NOT NULL DEFAULT 1 CHECK (tehnicno_brezhiben IN (0, 1)),
    blokiran_nastop INTEGER NOT NULL DEFAULT 0 CHECK (blokiran_nastop IN (0, 1)),
    izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),

    -- Cached scores & times across Disciplines I–VI
    obr_letve INTEGER NOT NULL DEFAULT 0,
    komb_rez INTEGER NOT NULL DEFAULT 0,
    prec_rez INTEGER NOT NULL DEFAULT 0,
    zasek INTEGER NOT NULL DEFAULT 0,
    klescenje INTEGER NOT NULL DEFAULT 0,
    balon INTEGER NOT NULL DEFAULT 0,
    cas_obr_letve REAL NOT NULL DEFAULT 0.0,
    cas_komb_rez REAL NOT NULL DEFAULT 0.0,
    cas_prec_rez REAL NOT NULL DEFAULT 0.0,
    cas_zasek REAL NOT NULL DEFAULT 0.0,
    cas_klescenje REAL NOT NULL DEFAULT 0.0,
    cas_balon REAL NOT NULL DEFAULT 0.0,

    -- ISO-8601 timestamp of last roster sync
    synced_at TEXT NOT NULL
);
