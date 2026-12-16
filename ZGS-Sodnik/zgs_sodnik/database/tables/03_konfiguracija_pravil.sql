-- ============================================================================
-- Table: konfiguracija_pravil (Singleton Synced Competition Rulebook)
-- File: database/tables/03_konfiguracija_pravil.sql
-- Relationships:
--   - Singleton synced rulebook row enforced via CHECK (id = 1)
-- ============================================================================

CREATE TABLE IF NOT EXISTS konfiguracija_pravil (
    -- Fixed singleton row ID
    id INTEGER PRIMARY KEY CHECK (id = 1),

    -- Competition identity synced from SK-Evidenca
    naziv_tekmovanja TEXT NOT NULL DEFAULT 'Državno tekmovanje lastnikov gozdov Slovenije',
    organizator TEXT NOT NULL DEFAULT 'Strojni krožek',
    kraj TEXT NOT NULL DEFAULT '',

    -- Rule profile ('drzavno' or 'lokalno')
    tip_tekmovanja TEXT NOT NULL DEFAULT 'drzavno' CHECK (tip_tekmovanja IN ('drzavno', 'lokalno')),

    -- Discipline VI (Balon) cutoff (seconds) & JSON ring points array
    balon_casovna_meja REAL NOT NULL DEFAULT 45.0 CHECK (balon_casovna_meja > 0),
    balon_tocke_polj_json TEXT NOT NULL DEFAULT '[45,30,20,10,5]',

    -- JSON map of enabled disciplines
    aktivne_discipline_json TEXT NOT NULL DEFAULT '{"obr_letve":true,"komb_rez":true,"prec_rez":true,"zasek":true,"klescenje":true,"balon":true}',

    -- Discipline IV (Zasek) limits
    zasek_optimalni_cas_sek INTEGER NOT NULL DEFAULT 90 CHECK (zasek_optimalni_cas_sek > 0),
    zasek_max_cas_sek INTEGER NOT NULL DEFAULT 120 CHECK (zasek_max_cas_sek >= zasek_optimalni_cas_sek),

    -- Discipline V (Klescenje) peg count & base points
    klescenje_stevilo_kolickov INTEGER NOT NULL DEFAULT 30 CHECK (klescenje_stevilo_kolickov > 0),
    klescenje_osnovne_tocke INTEGER NOT NULL DEFAULT 200 CHECK (klescenje_osnovne_tocke >= 0),

    -- Rule version from SK-Evidenca
    verzija_konfiguracije INTEGER NOT NULL DEFAULT 1,

    -- ISO-8601 timestamp of last rule sync
    synced_at TEXT NOT NULL
);
