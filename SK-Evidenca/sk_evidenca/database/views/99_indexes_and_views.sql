-- ============================================================================
-- SK-Evidenca Performance Indexes & Reporting Views
-- File: database/views/99_indexes_and_views.sql
-- ============================================================================

-- Foreign-key and query lookup indexes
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

-- View 1: Combined individual leaderboard with chain-drop forfeiture clamping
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

-- View 2: Signed discipline sheets enriched with competitor and competition context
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

-- View 3: First Aid station (/prva-pomoc) verification status per competitor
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
