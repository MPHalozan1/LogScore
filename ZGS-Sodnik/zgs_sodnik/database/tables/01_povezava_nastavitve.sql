-- ============================================================================
-- Table: povezava_nastavitve (Singleton Connection, Wi-Fi Burst & UI Prefs)
-- File: database/tables/01_povezava_nastavitve.sql
-- Relationships:
--   - Singleton configuration row enforced via CHECK (id = 1)
-- ============================================================================

CREATE TABLE IF NOT EXISTS povezava_nastavitve (
    -- Fixed singleton row ID
    id INTEGER PRIMARY KEY CHECK (id = 1),

    -- Host SK-Evidenca HTTP endpoint & security PIN
    srv_ip TEXT NOT NULL DEFAULT '192.168.137.1',
    srv_port TEXT NOT NULL DEFAULT '8080',
    srv_pin TEXT NOT NULL DEFAULT '1234',

    -- Hotspot credentials populated via unified Single QR onboarding
    wifi_ssid TEXT NOT NULL DEFAULT '',
    wifi_password TEXT NOT NULL DEFAULT '',

    -- UI preferences
    is_dark_mode INTEGER NOT NULL DEFAULT 0 CHECK (is_dark_mode IN (0, 1)),
    seed_color INTEGER NOT NULL DEFAULT 4281166415,
    prikazi_vse_discipline INTEGER NOT NULL DEFAULT 0 CHECK (prikazi_vse_discipline IN (0, 1)),

    -- ISO-8601 timestamps
    zadnja_sinhronizacija TEXT,
    updated_at TEXT NOT NULL
);
