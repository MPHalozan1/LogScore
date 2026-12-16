-- ============================================================================
-- Table: konfiguracije_tekmovanj (1:1 Competition Rulebook Configuration)
-- File: database/tables/02_konfiguracije_tekmovanj.sql
-- Relationships:
--   - Child (1:1) -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS konfiguracije_tekmovanj (
    -- Shared primary & foreign key linking 1:1 to the owning competition
    tekmovanje_id TEXT PRIMARY KEY
        REFERENCES tekmovanja(id) ON DELETE CASCADE,

    -- Official rule profile: locked 'drzavno' (ZGS/IALC 2022) or custom 'lokalno'
    tip TEXT NOT NULL CHECK (tip IN ('drzavno', 'lokalno')),

    -- Competition display title, organizer name, and location
    naziv_tekmovanja TEXT NOT NULL,
    organizator TEXT NOT NULL,
    kraj TEXT NOT NULL,

    -- JSON map of active discipline IDs (obr_letve..balon -> true/false)
    aktivne_discipline_json TEXT NOT NULL,

    -- Exhibition log-weight estimation toggle (Lokalno only) and actual weight (kg)
    vklopi_oceno_teze_hloda INTEGER NOT NULL DEFAULT 0 CHECK (vklopi_oceno_teze_hloda IN (0, 1)),
    dejanska_teza_hloda_kg REAL NOT NULL DEFAULT 0.0,

    -- Discipline VI (Balon) strict cutoff time (s) and JSON array of ring scores
    balon_max_cas_sek INTEGER NOT NULL DEFAULT 45 CHECK (balon_max_cas_sek > 0),
    balon_polja_tocke_json TEXT NOT NULL,

    -- Discipline IV (Zasek) optimal full-point time (s) and zero-point cutoff (s)
    zasek_optimalni_cas_sek INTEGER NOT NULL DEFAULT 90 CHECK (zasek_optimalni_cas_sek > 0),
    zasek_max_cas_sek INTEGER NOT NULL DEFAULT 120 CHECK (zasek_max_cas_sek >= zasek_optimalni_cas_sek),

    -- Discipline V (Klescenje) peg count and base score
    klescenje_stevilo_kolickov INTEGER NOT NULL DEFAULT 30 CHECK (klescenje_stevilo_kolickov > 0),
    klescenje_osnovne_tocke INTEGER NOT NULL DEFAULT 200 CHECK (klescenje_osnovne_tocke >= 0),

    -- Team leaderboard top-N member count and guest separation rules
    stevilo_clanov_ekipe INTEGER NOT NULL DEFAULT 3 CHECK (stevilo_clanov_ekipe > 0),
    locena_gostujoca_konkurenca INTEGER NOT NULL DEFAULT 1 CHECK (locena_gostujoca_konkurenca IN (0, 1)),
    gostujoce_ekipe_json TEXT NOT NULL,

    -- Mandatory safety gate blocking participation without declaration or First Aid
    blokiraj_brez_izjave_ali_prve_pomoci INTEGER NOT NULL DEFAULT 1 CHECK (blokiraj_brez_izjave_ali_prve_pomoci IN (0, 1)),

    -- Monotonically incremented rule version detected by ZGS-Sodnik clients
    verzija_konfiguracije INTEGER NOT NULL DEFAULT 1,

    -- ISO-8601 timestamp of last rule update (nullable)
    posodobljeno_ob TEXT
);
