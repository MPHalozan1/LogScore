-- ============================================================================
-- Table: discipline_katalog (Official ZGS / IALC 2022 Disciplines I–VI)
-- File: database/tables/04_discipline_katalog.sql
-- Relationships:
--   - Parent (1:N) -> meritveni_zapisniki(disciplina_id)
--   - Parent (1:N) -> cakalna_vrsta_burst(disciplina_id)
-- ============================================================================

CREATE TABLE IF NOT EXISTS discipline_katalog (
    -- Canonical cross-app discipline ID
    id TEXT PRIMARY KEY,

    -- Roman numeral ('I'..'VI') and protocol label ('Zapisnik I'..'Zapisnik VI')
    rimska_stevilka TEXT NOT NULL,
    zapisnik_oznaka TEXT NOT NULL,

    -- Full and compact Slovenian display titles
    naziv TEXT NOT NULL,
    kratki_naziv TEXT NOT NULL,

    -- Corresponding score and time field keys on TekmovalecModel
    kljuc_tocke TEXT NOT NULL,
    kljuc_cas TEXT NOT NULL,

    -- Official baseline maximum score
    max_tock INTEGER NOT NULL,

    -- Canonical ordering (1..6)
    vrstni_red INTEGER NOT NULL
);

-- Seed canonical ZGS / IALC 2022 disciplines
INSERT OR IGNORE INTO discipline_katalog
    (id, rimska_stevilka, zapisnik_oznaka, naziv, kratki_naziv, kljuc_tocke, kljuc_cas, max_tock, vrstni_red)
VALUES
    ('obr_letve', 'I', 'Zapisnik I', 'Menjava verige in obračanje letve', 'Menjava verige', 'obrLetve', 'casObrLetve', 140, 1),
    ('komb_rez', 'II', 'Zapisnik II', 'Kombinirani rez', 'Kombinirani rez', 'kombRez', 'casKombRez', 200, 2),
    ('prec_rez', 'III', 'Zapisnik III', 'Precizni rez', 'Precizni rez', 'precRez', 'casPrecRez', 250, 3),
    ('zasek', 'IV', 'Zapisnik IV', 'Zasek in podžagovanje', 'Zasek in podžag.', 'zasek', 'casZasek', 660, 4),
    ('klescenje', 'V', 'Zapisnik V', 'Kleščenje', 'Kleščenje', 'klescenje', 'casKlescenje', 400, 5),
    ('balon', 'VI', 'Zapisnik VI', 'Podiranje droga na balon', 'Podiranje na balon', 'balon', 'casBalon', 45, 6);
