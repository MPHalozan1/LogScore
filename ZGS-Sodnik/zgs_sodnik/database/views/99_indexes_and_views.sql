-- ============================================================================
-- ZGS-Sodnik Performance Indexes & Reporting Views
-- File: database/views/99_indexes_and_views.sql
-- ============================================================================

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

-- View 1: Pending Wi-Fi Burst items enriched with competitor & discipline labels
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

-- View 2: Competitor field progress summarizing scored vs. synced sheets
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
