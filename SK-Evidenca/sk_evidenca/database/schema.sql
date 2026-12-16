-- ============================================================================
-- SK-Evidenca Master SQLite 3 Schema (logscore_sk_evidenca.db)
-- File: database/schema.sql
-- Purpose: Self-contained DDL initializing PRAGMAs, all 11 tables, indexes,
--          and 3 reporting views in strict foreign-key dependency order.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. Runtime PRAGMAs
-- ----------------------------------------------------------------------------
PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;
PRAGMA synchronous = NORMAL;
PRAGMA foreign_keys = ON;

-- ----------------------------------------------------------------------------
-- 1. tekmovanja (Root Competition Aggregate)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tekmovanja (
    id TEXT PRIMARY KEY,
    datum TEXT NOT NULL,
    is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
    payload_json TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 2. konfiguracije_tekmovanj (1:1 Competition Rulebook)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS konfiguracije_tekmovanj (
    tekmovanje_id TEXT PRIMARY KEY
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    tip TEXT NOT NULL CHECK (tip IN ('drzavno', 'lokalno')),
    naziv_tekmovanja TEXT NOT NULL,
    organizator TEXT NOT NULL,
    kraj TEXT NOT NULL,
    aktivne_discipline_json TEXT NOT NULL,
    vklopi_oceno_teze_hloda INTEGER NOT NULL DEFAULT 0 CHECK (vklopi_oceno_teze_hloda IN (0, 1)),
    dejanska_teza_hloda_kg REAL NOT NULL DEFAULT 0.0,
    balon_max_cas_sek INTEGER NOT NULL DEFAULT 45 CHECK (balon_max_cas_sek > 0),
    balon_polja_tocke_json TEXT NOT NULL,
    zasek_optimalni_cas_sek INTEGER NOT NULL DEFAULT 90 CHECK (zasek_optimalni_cas_sek > 0),
    zasek_max_cas_sek INTEGER NOT NULL DEFAULT 120 CHECK (zasek_max_cas_sek >= zasek_optimalni_cas_sek),
    klescenje_stevilo_kolickov INTEGER NOT NULL DEFAULT 30 CHECK (klescenje_stevilo_kolickov > 0),
    klescenje_osnovne_tocke INTEGER NOT NULL DEFAULT 200 CHECK (klescenje_osnovne_tocke >= 0),
    stevilo_clanov_ekipe INTEGER NOT NULL DEFAULT 3 CHECK (stevilo_clanov_ekipe > 0),
    locena_gostujoca_konkurenca INTEGER NOT NULL DEFAULT 1 CHECK (locena_gostujoca_konkurenca IN (0, 1)),
    gostujoce_ekipe_json TEXT NOT NULL,
    blokiraj_brez_izjave_ali_prve_pomoci INTEGER NOT NULL DEFAULT 1 CHECK (blokiraj_brez_izjave_ali_prve_pomoci IN (0, 1)),
    verzija_konfiguracije INTEGER NOT NULL DEFAULT 1,
    posodobljeno_ob TEXT
);

-- ----------------------------------------------------------------------------
-- 3. predloge_pravil (Standalone Reusable Rule Templates)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS predloge_pravil (
    id TEXT PRIMARY KEY,
    ime_predloge TEXT NOT NULL DEFAULT '',
    payload_json TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 4. tekmovalci (1:N Competitors per Competition)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tekmovalci (
    id TEXT PRIMARY KEY,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    startna_st INTEGER NOT NULL DEFAULT 0,
    ime TEXT NOT NULL,
    priimek TEXT NOT NULL,
    ekipa TEXT NOT NULL DEFAULT '',
    kategorija TEXT NOT NULL DEFAULT 'domaciClan',
    datum_rojstva TEXT,
    email TEXT NOT NULL DEFAULT '',
    ice_telefon TEXT NOT NULL DEFAULT '',
    vrsta_dokumenta TEXT NOT NULL DEFAULT 'osebnaIzkaznica',
    stevilka_dokumenta TEXT NOT NULL DEFAULT '',
    identiteta_preverjena INTEGER NOT NULL DEFAULT 0 CHECK (identiteta_preverjena IN (0, 1)),
    ime_popisovalca TEXT NOT NULL DEFAULT '',
    cas_preverjanja_identitete TEXT,
    soglasje_zastopnika INTEGER NOT NULL DEFAULT 0 CHECK (soglasje_zastopnika IN (0, 1)),
    ime_zastopnika TEXT NOT NULL DEFAULT '',
    podpis_zastopnika TEXT NOT NULL DEFAULT '',
    izjava_podpisana INTEGER NOT NULL DEFAULT 0 CHECK (izjava_podpisana IN (0, 1)),
    podpis_izjave TEXT NOT NULL DEFAULT '',
    cas_podpisa_izjave TEXT,
    blokiran_nastop INTEGER NOT NULL DEFAULT 0 CHECK (blokiran_nastop IN (0, 1)),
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
    ocena_teze_hloda_kg REAL,
    izgubljeno_obracanje_letve INTEGER NOT NULL DEFAULT 0 CHECK (izgubljeno_obracanje_letve IN (0, 1)),
    razlog_izgube_obr_letve TEXT NOT NULL DEFAULT ''
);

-- ----------------------------------------------------------------------------
-- 5. tehnicni_pregledi_zage (1:1 20-Point Saw Inspection)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tehnicni_pregledi_zage (
    tekmovalec_id TEXT PRIMARY KEY
        REFERENCES tekmovalci(id) ON DELETE CASCADE,
    skupina_zage INTEGER NOT NULL DEFAULT 2 CHECK (skupina_zage IN (1, 2)),
    model_zage TEXT NOT NULL DEFAULT '',
    stevilo_matic INTEGER NOT NULL DEFAULT 2 CHECK (stevilo_matic IN (1, 2)),
    ima_prvo_pomoc INTEGER NOT NULL DEFAULT 0 CHECK (ima_prvo_pomoc IN (0, 1)),
    tocke_pregleda_json TEXT NOT NULL,
    stevilo_ok_tock INTEGER NOT NULL DEFAULT 0 CHECK (stevilo_ok_tock BETWEEN 0 AND 20),
    tehnicno_brezhiben INTEGER NOT NULL DEFAULT 0 CHECK (tehnicno_brezhiben IN (0, 1)),
    pregledovalec TEXT NOT NULL DEFAULT '',
    cas_pregleda TEXT,
    opomba TEXT NOT NULL DEFAULT ''
);

-- ----------------------------------------------------------------------------
-- 6. sodniki_zgs (1:N Official ZGS Judges)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS sodniki_zgs (
    sodnik_id TEXT PRIMARY KEY,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    ime TEXT NOT NULL,
    priimek TEXT NOT NULL,
    enota TEXT NOT NULL DEFAULT 'ZGS',
    vloga TEXT NOT NULL DEFAULT 'Vodja discipline',
    discipline_json TEXT NOT NULL DEFAULT '[]',
    podpis_sodnika TEXT NOT NULL DEFAULT '',
    ip_naslov TEXT NOT NULL DEFAULT '',
    zadnji_ping TEXT
);

-- ----------------------------------------------------------------------------
-- 7. delavci_redarji (1:N Workers & Stewards)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS delavci_redarji (
    id TEXT PRIMARY KEY,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    ime TEXT NOT NULL,
    vloga_pripis TEXT NOT NULL DEFAULT ''
);

-- ----------------------------------------------------------------------------
-- 8. zapisniki_disciplin (1:N Signed Discipline Sheets I–VI)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS zapisniki_disciplin (
    id TEXT PRIMARY KEY,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci(id) ON DELETE CASCADE,
    disciplina_id TEXT NOT NULL,
    client_uuid TEXT UNIQUE,
    tocke INTEGER NOT NULL DEFAULT 0,
    cas REAL NOT NULL DEFAULT 0.0,
    stoparica1 REAL,
    stoparica2 REAL,
    meritve_json TEXT NOT NULL DEFAULT '{}',
    kazenske_tocke_json TEXT NOT NULL DEFAULT '[]',
    skupaj_plus INTEGER NOT NULL DEFAULT 0,
    skupaj_minus INTEGER NOT NULL DEFAULT 0,
    izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),
    pritozba INTEGER NOT NULL DEFAULT 0 CHECK (pritozba IN (0, 1)),
    opomba TEXT NOT NULL DEFAULT '',
    podpis_tekmovalca TEXT NOT NULL DEFAULT '',
    podpis_sodnika TEXT NOT NULL DEFAULT '',
    sodnik_ime TEXT NOT NULL DEFAULT '',
    sodnik_priimek TEXT NOT NULL DEFAULT '',
    sodnik_enota TEXT NOT NULL DEFAULT '',
    sodnik_vloga TEXT NOT NULL DEFAULT '',
    cas_zakljucka TEXT NOT NULL,
    UNIQUE (tekmovanje_id, tekmovalec_id, disciplina_id)
);

-- ----------------------------------------------------------------------------
-- 9. prejeti_zapisniki_uuid (Wi-Fi Burst Idempotency Ledger)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS prejeti_zapisniki_uuid (
    client_uuid TEXT PRIMARY KEY,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci(id) ON DELETE CASCADE,
    disciplina_id TEXT NOT NULL,
    response_json TEXT,
    received_at TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 10. prva_pomoc_zapisniki (First Aid Station /prva-pomoc Records)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS prva_pomoc_zapisniki (
    id TEXT PRIMARY KEY,
    client_uuid TEXT UNIQUE,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci(id) ON DELETE CASCADE,
    startna_st INTEGER NOT NULL DEFAULT 0,
    tekmovalec_ime TEXT NOT NULL DEFAULT '',
    ima_osebno_prvo_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (ima_osebno_prvo_pomoc IN (0, 1)),
    opravil INTEGER NOT NULL DEFAULT 1 CHECK (opravil IN (0, 1)),
    tocke INTEGER NOT NULL DEFAULT 0,
    opomba TEXT NOT NULL DEFAULT '',
    ocenjevalec_ime TEXT NOT NULL DEFAULT '',
    ocenjevalec_enota TEXT NOT NULL DEFAULT '',
    podpis_tekmovalca TEXT NOT NULL DEFAULT '',
    podpis_ocenjevalca TEXT NOT NULL DEFAULT '',
    cas_vpisa TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 11. dnevnik_sprememb (1:N Competition Audit & Change Log)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dnevnik_sprememb (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    cas TEXT NOT NULL,
    sporocilo TEXT NOT NULL,
    is_error INTEGER NOT NULL DEFAULT 0 CHECK (is_error IN (0, 1)),
    is_warning INTEGER NOT NULL DEFAULT 0 CHECK (is_warning IN (0, 1))
);

-- ----------------------------------------------------------------------------
-- 12. Indexes & Views
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_tekmovalci_tekmovanje
    ON tekmovalci (tekmovanje_id, startna_st);

CREATE INDEX IF NOT EXISTS idx_tekmovalci_ekipa
    ON tekmovalci (tekmovanje_id, ekipa);

CREATE INDEX IF NOT EXISTS idx_sodniki_tekmovanje
    ON sodniki_zgs (tekmovanje_id);

CREATE INDEX IF NOT EXISTS idx_delavci_tekmovanje
    ON delavci_redarji (tekmovanje_id);

CREATE INDEX IF NOT EXISTS idx_zapisniki_tekmovalec
    ON zapisniki_disciplin (tekmovalec_id, disciplina_id);

CREATE INDEX IF NOT EXISTS idx_uuid_tekmovanje
    ON prejeti_zapisniki_uuid (tekmovanje_id, received_at);

CREATE INDEX IF NOT EXISTS idx_prva_pomoc_tekmovanje
    ON prva_pomoc_zapisniki (tekmovanje_id, startna_st);

CREATE INDEX IF NOT EXISTS idx_prva_pomoc_tekmovalec
    ON prva_pomoc_zapisniki (tekmovalec_id);

CREATE INDEX IF NOT EXISTS idx_dnevnik_tekmovanje
    ON dnevnik_sprememb (tekmovanje_id, cas);

CREATE VIEW IF NOT EXISTS v_skupna_lestvica AS
SELECT
    t.tekmovanje_id,
    t.id AS tekmovalec_id,
    t.startna_st,
    t.ime,
    t.priimek,
    t.ekipa,
    t.kategorija,
    CASE WHEN t.izgubljeno_obracanje_letve = 1 THEN 0 ELSE t.obr_letve END AS obr_letve_veljavne,
    t.komb_rez,
    t.prec_rez,
    t.zasek,
    t.klescenje,
    t.balon,
    (CASE WHEN t.izgubljeno_obracanje_letve = 1 THEN 0 ELSE t.obr_letve END
        + t.komb_rez + t.prec_rez + t.zasek + t.klescenje + t.balon) AS skupaj_tocke,
    ROUND(
        t.cas_obr_letve + t.cas_komb_rez + t.cas_prec_rez
        + t.cas_zasek + t.cas_klescenje + t.cas_balon,
        2
    ) AS skupaj_cas,
    COALESCE(tp.ima_prvo_pomoc, 0) AS ima_prvo_pomoc,
    COALESCE(tp.tehnicno_brezhiben, 0) AS tehnicno_brezhiben,
    t.izjava_podpisana,
    t.blokiran_nastop,
    t.izgubljeno_obracanje_letve
FROM tekmovalci t
LEFT JOIN tehnicni_pregledi_zage tp
    ON tp.tekmovalec_id = t.id
ORDER BY skupaj_tocke DESC, t.zasek DESC, t.klescenje DESC, t.startna_st ASC;

CREATE VIEW IF NOT EXISTS v_zapisniki_pregled AS
SELECT
    z.id,
    z.tekmovanje_id,
    k.naziv_tekmovanja,
    z.tekmovalec_id,
    t.startna_st,
    t.ime || ' ' || t.priimek AS tekmovalec_ime,
    t.ekipa,
    z.disciplina_id,
    z.client_uuid,
    z.tocke,
    z.cas,
    z.skupaj_plus,
    z.skupaj_minus,
    z.izguba_obracanja_letve,
    z.pritozba,
    z.sodnik_ime || ' ' || z.sodnik_priimek AS sodnik_polno_ime,
    z.cas_zakljucka
FROM zapisniki_disciplin z
JOIN tekmovalci t
    ON t.id = z.tekmovalec_id
LEFT JOIN konfiguracije_tekmovanj k
    ON k.tekmovanje_id = z.tekmovanje_id;

CREATE VIEW IF NOT EXISTS v_prva_pomoc_status AS
SELECT
    t.tekmovanje_id,
    t.id AS tekmovalec_id,
    t.startna_st,
    t.ime || ' ' || t.priimek AS tekmovalec_ime,
    t.ekipa,
    COALESCE(tp.ima_prvo_pomoc, 0) AS tehnicni_pregled_1_pomoc,
    pp.id AS zapisnik_id,
    pp.client_uuid,
    pp.opravil,
    pp.tocke,
    pp.ocenjevalec_ime,
    pp.cas_vpisa
FROM tekmovalci t
LEFT JOIN tehnicni_pregledi_zage tp
    ON tp.tekmovalec_id = t.id
LEFT JOIN prva_pomoc_zapisniki pp
    ON pp.tekmovalec_id = t.id;
