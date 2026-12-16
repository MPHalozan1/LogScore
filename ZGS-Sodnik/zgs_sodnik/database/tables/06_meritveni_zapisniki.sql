-- ============================================================================
-- Table: meritveni_zapisniki (Signed Digital Scoring Sheets I–VI)
-- File: database/tables/06_meritveni_zapisniki.sql
-- Relationships:
--   - Child (N:1)  -> tekmovalci_predpomnilnik(id) via tekmovalec_id (ON DELETE CASCADE)
--   - Child (N:1)  -> discipline_katalog(id) via disciplina_id
--   - Child (N:1)  -> sodnik_profil(sodnik_id) via sodnik_id (ON DELETE SET NULL)
--   - Parent (1:N) -> meritve_postavke(zapisnik_id) (ON DELETE CASCADE)
--   - Parent (1:1) -> varnostne_kazni(zapisnik_id) (ON DELETE CASCADE)
--   - Parent (0..N)-> cakalna_vrsta_burst(zapisnik_id) (ON DELETE SET NULL)
-- ============================================================================

CREATE TABLE IF NOT EXISTS meritveni_zapisniki (
    -- Primary sheet ID
    id_zapisnika TEXT PRIMARY KEY,

    -- RFC-4122 UUID v4 used for idempotent POST /api/rezultat delivery
    client_uuid TEXT UNIQUE,

    -- Foreign keys linking to competitor, discipline, and signing judge
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci_predpomnilnik(id) ON DELETE CASCADE,
    disciplina_id TEXT NOT NULL
        REFERENCES discipline_katalog(id),
    sodnik_id TEXT
        REFERENCES sodnik_profil(sodnik_id) ON DELETE SET NULL,

    -- Competitor snapshot
    startna_st INTEGER NOT NULL,
    ime_tekmovalca TEXT NOT NULL,
    priimek_tekmovalca TEXT NOT NULL,
    ekipa TEXT NOT NULL DEFAULT '',
    zapisnik_oznaka TEXT NOT NULL,
    disciplina_naziv TEXT NOT NULL,

    -- Dual-stopwatch timings (seconds) and arithmetic mean flag
    cas1 REAL NOT NULL DEFAULT 0.0,
    cas2 REAL,
    uporabljena_sredina INTEGER NOT NULL DEFAULT 0 CHECK (uporabljena_sredina IN (0, 1)),
    koncni_cas REAL NOT NULL DEFAULT 0.0,

    -- First Aid gate & saw metadata snapshot
    osebna_prva_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (osebna_prva_pomoc IN (0, 1)),
    skupina_zage_ali_matic_opis TEXT NOT NULL DEFAULT '',

    -- Raw *Vhod.toJson() snapshot enabling full UI re-hydration on edit
    surove_stanje_json TEXT NOT NULL DEFAULT '{}',

    -- Score breakdown
    tocke_cas INTEGER NOT NULL DEFAULT 0,
    tocke_kakovost INTEGER NOT NULL DEFAULT 0,
    sk_plus INTEGER NOT NULL DEFAULT 0,
    sk_minus INTEGER NOT NULL DEFAULT 0,
    skupaj_tock INTEGER NOT NULL DEFAULT 0,

    -- Zero-score & cross-discipline forfeiture / tie-break fields
    nic_tock_za_nalogo INTEGER NOT NULL DEFAULT 0 CHECK (nic_tock_za_nalogo IN (0, 1)),
    razlog_nic_tock TEXT NOT NULL DEFAULT '',
    izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),
    ostanek_odstopanje_mm REAL,

    -- Formal appeal (pritozba) without competitor signature
    pritozba INTEGER NOT NULL DEFAULT 0 CHECK (pritozba IN (0, 1)),
    razlog_pritozbe TEXT NOT NULL DEFAULT '',

    -- Judge snapshot & compact vector signatures (competitor always blank on new run)
    sodnik_ime TEXT NOT NULL DEFAULT '',
    sodnik_priimek TEXT NOT NULL DEFAULT '',
    sodnik_enota TEXT NOT NULL DEFAULT '',
    sodnik_vloga TEXT NOT NULL DEFAULT '',
    podpis_sodnika TEXT NOT NULL DEFAULT '',
    podpis_tekmovalca TEXT NOT NULL DEFAULT '',

    -- ISO-8601 completion timestamp & sync acknowledgement flag
    casovni_zig_iso TEXT NOT NULL,
    sinhronizirano INTEGER NOT NULL DEFAULT 0 CHECK (sinhronizirano IN (0, 1)),

    -- At most one active local sheet per competitor and discipline
    UNIQUE (tekmovalec_id, disciplina_id)
);
