-- ============================================================================
-- ZGS-Sodnik Master SQLite 3 Schema (logscore_zgs_sodnik.db)
-- File: database/schema.sql
-- Purpose: Self-contained DDL initializing PRAGMAs, all 9 tables, canonical
--          discipline seed rows, indexes, and 2 reporting views.
-- ============================================================================

PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;
PRAGMA synchronous = NORMAL;
PRAGMA foreign_keys = ON;

-- ----------------------------------------------------------------------------
-- 1. povezava_nastavitve (Singleton Connection, Wi-Fi Burst & UI Prefs)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS povezava_nastavitve (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    srv_ip TEXT NOT NULL DEFAULT '192.168.137.1',
    srv_port TEXT NOT NULL DEFAULT '8080',
    srv_pin TEXT NOT NULL DEFAULT '1234',
    wifi_ssid TEXT NOT NULL DEFAULT '',
    wifi_password TEXT NOT NULL DEFAULT '',
    is_dark_mode INTEGER NOT NULL DEFAULT 0 CHECK (is_dark_mode IN (0, 1)),
    seed_color INTEGER NOT NULL DEFAULT 4281166415,
    prikazi_vse_discipline INTEGER NOT NULL DEFAULT 0 CHECK (prikazi_vse_discipline IN (0, 1)),
    zadnja_sinhronizacija TEXT,
    updated_at TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 2. sodnik_profil (Judge Identity & Reusable Compact Vector Signature)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS sodnik_profil (
    sodnik_id TEXT PRIMARY KEY,
    ime TEXT NOT NULL DEFAULT '',
    priimek TEXT NOT NULL DEFAULT '',
    enota TEXT NOT NULL DEFAULT '',
    vloga TEXT NOT NULL DEFAULT 'Vodja discipline',
    dodeljene_discipline_json TEXT NOT NULL DEFAULT '["obr_letve","komb_rez","prec_rez","zasek","klescenje","balon"]',
    podpis_sodnika TEXT NOT NULL DEFAULT '',
    updated_at TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 3. konfiguracija_pravil (Singleton Synced Competition Rulebook)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS konfiguracija_pravil (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    naziv_tekmovanja TEXT NOT NULL DEFAULT 'Državno tekmovanje lastnikov gozdov Slovenije',
    organizator TEXT NOT NULL DEFAULT 'Strojni krožek',
    kraj TEXT NOT NULL DEFAULT '',
    tip_tekmovanja TEXT NOT NULL DEFAULT 'drzavno' CHECK (tip_tekmovanja IN ('drzavno', 'lokalno')),
    balon_casovna_meja REAL NOT NULL DEFAULT 45.0 CHECK (balon_casovna_meja > 0),
    balon_tocke_polj_json TEXT NOT NULL DEFAULT '[45,30,20,10,5]',
    aktivne_discipline_json TEXT NOT NULL DEFAULT '{"obr_letve":true,"komb_rez":true,"prec_rez":true,"zasek":true,"klescenje":true,"balon":true}',
    zasek_optimalni_cas_sek INTEGER NOT NULL DEFAULT 90 CHECK (zasek_optimalni_cas_sek > 0),
    zasek_max_cas_sek INTEGER NOT NULL DEFAULT 120 CHECK (zasek_max_cas_sek >= zasek_optimalni_cas_sek),
    klescenje_stevilo_kolickov INTEGER NOT NULL DEFAULT 30 CHECK (klescenje_stevilo_kolickov > 0),
    klescenje_osnovne_tocke INTEGER NOT NULL DEFAULT 200 CHECK (klescenje_osnovne_tocke >= 0),
    verzija_konfiguracije INTEGER NOT NULL DEFAULT 1,
    synced_at TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 4. discipline_katalog (Official ZGS / IALC 2022 Disciplines I–VI)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS discipline_katalog (
    id TEXT PRIMARY KEY,
    rimska_stevilka TEXT NOT NULL,
    zapisnik_oznaka TEXT NOT NULL,
    naziv TEXT NOT NULL,
    kratki_naziv TEXT NOT NULL,
    kljuc_tocke TEXT NOT NULL,
    kljuc_cas TEXT NOT NULL,
    max_tock INTEGER NOT NULL,
    vrstni_red INTEGER NOT NULL
);

INSERT OR IGNORE INTO discipline_katalog
    (id, rimska_stevilka, zapisnik_oznaka, naziv, kratki_naziv, kljuc_tocke, kljuc_cas, max_tock, vrstni_red)
VALUES
    ('obr_letve', 'I', 'Zapisnik I', 'Menjava verige in obračanje letve', 'Menjava verige', 'obrLetve', 'casObrLetve', 140, 1),
    ('komb_rez', 'II', 'Zapisnik II', 'Kombinirani rez', 'Kombinirani rez', 'kombRez', 'casKombRez', 200, 2),
    ('prec_rez', 'III', 'Zapisnik III', 'Precizni rez', 'Precizni rez', 'precRez', 'casPrecRez', 250, 3),
    ('zasek', 'IV', 'Zapisnik IV', 'Zasek in podžagovanje', 'Zasek in podžag.', 'zasek', 'casZasek', 660, 4),
    ('klescenje', 'V', 'Zapisnik V', 'Kleščenje', 'Kleščenje', 'klescenje', 'casKlescenje', 400, 5),
    ('balon', 'VI', 'Zapisnik VI', 'Podiranje droga na balon', 'Podiranje na balon', 'balon', 'casBalon', 45, 6);

-- ----------------------------------------------------------------------------
-- 5. tekmovalci_predpomnilnik (Offline Cached Competitor Roster)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tekmovalci_predpomnilnik (
    id TEXT PRIMARY KEY,
    startna_st INTEGER NOT NULL,
    ime TEXT NOT NULL,
    priimek TEXT NOT NULL,
    ekipa TEXT NOT NULL DEFAULT '',
    kategorija TEXT NOT NULL DEFAULT '',
    stevilo_matic INTEGER NOT NULL DEFAULT 2 CHECK (stevilo_matic IN (1, 2)),
    skupina_zage INTEGER NOT NULL DEFAULT 2 CHECK (skupina_zage IN (1, 2)),
    ima_prvo_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (ima_prvo_pomoc IN (0, 1)),
    izjava_podpisana INTEGER NOT NULL DEFAULT 1 CHECK (izjava_podpisana IN (0, 1)),
    tehnicno_brezhiben INTEGER NOT NULL DEFAULT 1 CHECK (tehnicno_brezhiben IN (0, 1)),
    blokiran_nastop INTEGER NOT NULL DEFAULT 0 CHECK (blokiran_nastop IN (0, 1)),
    izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),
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
    synced_at TEXT NOT NULL
);

-- ----------------------------------------------------------------------------
-- 6. meritveni_zapisniki (Signed Digital Scoring Sheets I–VI)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS meritveni_zapisniki (
    id_zapisnika TEXT PRIMARY KEY,
    client_uuid TEXT UNIQUE,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci_predpomnilnik(id) ON DELETE CASCADE,
    disciplina_id TEXT NOT NULL
        REFERENCES discipline_katalog(id),
    sodnik_id TEXT
        REFERENCES sodnik_profil(sodnik_id) ON DELETE SET NULL,
    startna_st INTEGER NOT NULL,
    ime_tekmovalca TEXT NOT NULL,
    priimek_tekmovalca TEXT NOT NULL,
    ekipa TEXT NOT NULL DEFAULT '',
    zapisnik_oznaka TEXT NOT NULL,
    disciplina_naziv TEXT NOT NULL,
    cas1 REAL NOT NULL DEFAULT 0.0,
    cas2 REAL,
    uporabljena_sredina INTEGER NOT NULL DEFAULT 0 CHECK (uporabljena_sredina IN (0, 1)),
    koncni_cas REAL NOT NULL DEFAULT 0.0,
    osebna_prva_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (osebna_prva_pomoc IN (0, 1)),
    skupina_zage_ali_matic_opis TEXT NOT NULL DEFAULT '',
    surove_stanje_json TEXT NOT NULL DEFAULT '{}',
    tocke_cas INTEGER NOT NULL DEFAULT 0,
    tocke_kakovost INTEGER NOT NULL DEFAULT 0,
    sk_plus INTEGER NOT NULL DEFAULT 0,
    sk_minus INTEGER NOT NULL DEFAULT 0,
    skupaj_tock INTEGER NOT NULL DEFAULT 0,
    nic_tock_za_nalogo INTEGER NOT NULL DEFAULT 0 CHECK (nic_tock_za_nalogo IN (0, 1)),
    razlog_nic_tock TEXT NOT NULL DEFAULT '',
    izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),
    ostanek_odstopanje_mm REAL,
    pritozba INTEGER NOT NULL DEFAULT 0 CHECK (pritozba IN (0, 1)),
    razlog_pritozbe TEXT NOT NULL DEFAULT '',
    sodnik_ime TEXT NOT NULL DEFAULT '',
    sodnik_priimek TEXT NOT NULL DEFAULT '',
    sodnik_enota TEXT NOT NULL DEFAULT '',
    sodnik_vloga TEXT NOT NULL DEFAULT '',
    podpis_sodnika TEXT NOT NULL DEFAULT '',
    podpis_tekmovalca TEXT NOT NULL DEFAULT '',
    casovni_zig_iso TEXT NOT NULL,
    sinhronizirano INTEGER NOT NULL DEFAULT 0 CHECK (sinhronizirano IN (0, 1)),
    UNIQUE (tekmovalec_id, disciplina_id)
);

-- ----------------------------------------------------------------------------
-- 7. meritve_postavke (1:N Tabular Measurement & Penalty Line Items)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS meritve_postavke (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    zapisnik_id TEXT NOT NULL
        REFERENCES meritveni_zapisniki(id_zapisnika) ON DELETE CASCADE,
    vrstni_red INTEGER NOT NULL DEFAULT 0,
    zaporedna_st TEXT NOT NULL,
    naziv TEXT NOT NULL,
    enota TEXT NOT NULL,
    rezultat_opis TEXT NOT NULL,
    tocke_plus INTEGER,
    tocke_minus INTEGER,
    opomba TEXT NOT NULL DEFAULT ''
);

-- ----------------------------------------------------------------------------
-- 8. varnostne_kazni (1:1 Preglednica 1 Safety Gate & 10 Rules)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS varnostne_kazni (
    zapisnik_id TEXT PRIMARY KEY
        REFERENCES meritveni_zapisniki(id_zapisnika) ON DELETE CASCADE,
    osebna_prva_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (osebna_prva_pomoc IN (0, 1)),
    vstop_brez_poziva INTEGER NOT NULL DEFAULT 0 CHECK (vstop_brez_poziva IN (0, 1)),
    brez_predpisane_ovo_stevec INTEGER NOT NULL DEFAULT 0 CHECK (brez_predpisane_ovo_stevec >= 0),
    nepravilen_vziganje INTEGER NOT NULL DEFAULT 0 CHECK (nepravilen_vziganje IN (0, 1)),
    dotik_verige INTEGER NOT NULL DEFAULT 0 CHECK (dotik_verige IN (0, 1)),
    uporaba_z_eno_roko INTEGER NOT NULL DEFAULT 0 CHECK (uporaba_z_eno_roko IN (0, 1)),
    premikanje_pri_vrteci_verigi_stevec INTEGER NOT NULL DEFAULT 0 CHECK (premikanje_pri_vrteci_verigi_stevec >= 0),
    prenasanje_brez_scitnika_stevec INTEGER NOT NULL DEFAULT 0 CHECK (prenasanje_brez_scitnika_stevec >= 0),
    zaga_ne_vzge_v_5_min INTEGER NOT NULL DEFAULT 0 CHECK (zaga_ne_vzge_v_5_min IN (0, 1)),
    poskodba_brez_oskrbe_stevec INTEGER NOT NULL DEFAULT 0 CHECK (poskodba_brez_oskrbe_stevec >= 0),
    poskodba_z_zdravnisko_oskrbo INTEGER NOT NULL DEFAULT 0 CHECK (poskodba_z_zdravnisko_oskrbo IN (0, 1))
);

-- ----------------------------------------------------------------------------
-- 9. cakalna_vrsta_burst (Deduplicated Wi-Fi Burst Offline Upload Queue)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cakalna_vrsta_burst (
    client_uuid TEXT PRIMARY KEY,
    zapisnik_id TEXT
        REFERENCES meritveni_zapisniki(id_zapisnika) ON DELETE SET NULL,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci_predpomnilnik(id) ON DELETE CASCADE,
    disciplina_id TEXT NOT NULL
        REFERENCES discipline_katalog(id),
    payload_json TEXT NOT NULL,
    poskusi INTEGER NOT NULL DEFAULT 0 CHECK (poskusi >= 0),
    zadnja_napaka TEXT NOT NULL DEFAULT '',
    ustvarjeno_ob TEXT NOT NULL,
    zadnji_poskus_ob TEXT,
    UNIQUE (tekmovalec_id, disciplina_id)
);

-- ----------------------------------------------------------------------------
-- 10. Indexes & Views
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_tekmovalci_startna
    ON tekmovalci_predpomnilnik (startna_st);

CREATE INDEX IF NOT EXISTS idx_zapisniki_tekmovalec
    ON meritveni_zapisniki (tekmovalec_id, disciplina_id);

CREATE INDEX IF NOT EXISTS idx_zapisniki_unsynced
    ON meritveni_zapisniki (sinhronizirano, casovni_zig_iso);

CREATE INDEX IF NOT EXISTS idx_postavke_zapisnik
    ON meritve_postavke (zapisnik_id, vrstni_red);

CREATE INDEX IF NOT EXISTS idx_burst_created
    ON cakalna_vrsta_burst (ustvarjeno_ob);

CREATE VIEW IF NOT EXISTS v_cakajoci_burst AS
SELECT
    q.client_uuid,
    q.zapisnik_id,
    t.startna_st,
    t.ime || ' ' || t.priimek AS tekmovalec_ime,
    t.ekipa,
    d.rimska_stevilka,
    d.kratki_naziv AS disciplina_naziv,
    q.poskusi,
    q.zadnja_napaka,
    q.ustvarjeno_ob,
    q.zadnji_poskus_ob
FROM cakalna_vrsta_burst q
JOIN tekmovalci_predpomnilnik t
    ON t.id = q.tekmovalec_id
JOIN discipline_katalog d
    ON d.id = q.disciplina_id
ORDER BY q.ustvarjeno_ob ASC;

CREATE VIEW IF NOT EXISTS v_tekmovalec_napredek AS
SELECT
    t.id AS tekmovalec_id,
    t.startna_st,
    t.ime || ' ' || t.priimek AS tekmovalec_ime,
    t.ekipa,
    t.ima_prvo_pomoc,
    t.izjava_podpisana,
    t.blokiran_nastop,
    COUNT(m.id_zapisnika) AS stevilo_ocenjenih_disciplin,
    SUM(CASE WHEN m.sinhronizirano = 1 THEN 1 ELSE 0 END) AS stevilo_sinhroniziranih,
    SUM(CASE WHEN m.sinhronizirano = 0 THEN 1 ELSE 0 END) AS caka_na_burst
FROM tekmovalci_predpomnilnik t
LEFT JOIN meritveni_zapisniki m
    ON m.tekmovalec_id = t.id
GROUP BY
    t.id, t.startna_st, t.ime, t.priimek, t.ekipa,
    t.ima_prvo_pomoc, t.izjava_podpisana, t.blokiran_nastop
ORDER BY t.startna_st ASC;
