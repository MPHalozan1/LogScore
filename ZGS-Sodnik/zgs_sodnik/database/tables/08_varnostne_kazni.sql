-- ============================================================================
-- Table: varnostne_kazni (1:1 Preglednica 1 Safety Gate & 10 Rules)
-- File: database/tables/08_varnostne_kazni.sql
-- Relationships:
--   - Child (1:1) -> meritveni_zapisniki(id_zapisnika) via zapisnik_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS varnostne_kazni (
    -- Shared primary & foreign key linking 1:1 to the scoring sheet
    zapisnik_id TEXT PRIMARY KEY
        REFERENCES meritveni_zapisniki(id_zapisnika) ON DELETE CASCADE,

    -- Mandatory start gate: FALSE zeroes the entire discipline score
    osebna_prva_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (osebna_prva_pomoc IN (0, 1)),

    -- Rules 1..10 from Pravilnik ZGS / IALC 2022 Preglednica 1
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
