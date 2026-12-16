-- ============================================================================
-- Table: prejeti_zapisniki_uuid (Wi-Fi Burst Idempotency Ledger)
-- File: database/tables/09_prejeti_zapisniki_uuid.sql
-- Purpose: Guarantees that duplicate POST /api/rezultat retries during
--          Wi-Fi Burst jitter windows return 200 OK {duplicate: true} without
--          re-applying scores or duplicating Live TV feed events.
-- Relationships:
--   - Child (N:1) -> tekmovanja(id) via tekmovanje_id (ON DELETE CASCADE)
--   - Child (N:1) -> tekmovalci(id) via tekmovalec_id (ON DELETE CASCADE)
-- ============================================================================

CREATE TABLE IF NOT EXISTS prejeti_zapisniki_uuid (
    -- RFC-4122 UUID v4 generated once per signed sheet on ZGS-Sodnik
    client_uuid TEXT PRIMARY KEY,

    -- Target competition and competitor
    tekmovanje_id TEXT NOT NULL
        REFERENCES tekmovanja(id) ON DELETE CASCADE,
    tekmovalec_id TEXT NOT NULL
        REFERENCES tekmovalci(id) ON DELETE CASCADE,

    -- Target discipline ID
    disciplina_id TEXT NOT NULL,

    -- Optional cached JSON response payload
    response_json TEXT,

    -- ISO-8601 server ingestion timestamp
    received_at TEXT NOT NULL
);
