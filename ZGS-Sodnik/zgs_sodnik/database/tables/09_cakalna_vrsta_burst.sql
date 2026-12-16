-- ============================================================================
-- Table: cakalna_vrsta_burst (Deduplicated Wi-Fi Burst Offline Upload Queue)
-- File: database/tables/09_cakalna_vrsta_burst.sql
-- Relationships:
--   - Child (N:1) -> meritveni_zapisniki(id_zapisnika) via zapisnik_id (ON DELETE SET NULL)
--   - Child (N:1) -> tekmovalci_predpomnilnik(id) via tekmovalec_id (ON DELETE CASCADE)
--   - Child (N:1) -> discipline_katalog(id) via disciplina_id
-- ============================================================================

CREATE TABLE IF NOT EXISTS cakalna_vrsta_burst (
    -- RFC-4122 UUID v4 sent inside POST /api/rezultat for server-side idempotency
    client_uuid TEXT PRIMARY KEY,

    -- Optional link to the full local MeritveniZapisnik row
    zapisnik_id TEXT
        REFERENCES meritveni_zapisniki(id_zapisnika) ON DELETE SET NULL,

    -- Deduplication composite pair ensuring only the newest edit per (competitor, discipline) stays queued
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci_predpomnilnik(id) ON DELETE CASCADE,
    disciplina_id TEXT NOT NULL
        REFERENCES discipline_katalog(id),

    -- Ready-to-send POST /api/rezultat UTF-8 JSON payload
    payload_json TEXT NOT NULL,

    -- Burst retry telemetry (up to 3 jittered attempts of 2–5 s when 8/8 hotspot slots are busy)
    poskusi INTEGER NOT NULL DEFAULT 0 CHECK (poskusi >= 0),
    zadnja_napaka TEXT NOT NULL DEFAULT '',
    ustvarjeno_ob TEXT NOT NULL,
    zadnji_poskus_ob TEXT,

    UNIQUE (tekmovalec_id, disciplina_id)
);
