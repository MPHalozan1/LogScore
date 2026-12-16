# ZGS-Sodnik Relational Database (`logscore_zgs_sodnik.db`)

Modular SQLite 3 WAL schema modeling the offline-first field state and Wi-Fi Burst synchronization queue for **ZGS-Sodnik**.

## Runtime Mapping Note

At runtime on Android/iOS, `PovezavaProvider` (`lib/backend/povezava_backend.dart`) persists state via `SharedPreferences` (`srv_ip`, `srv_port`, `srv_pin`, `srv_wifi_ssid`, `srv_wifi_pass`, `sodnik_profil_json`, `konfiguracija_pravil_json`, `cached_tekmovalci`, `cached_queue`, `cached_zapisniki_json`) plus the dual-written `<appDocs>/zgs_zapisniki.json` backup file. Each relational table in `database/tables/` maps 1:1 to those domain models and keys so the mobile client schema is fully documented, queryable, and ready for direct SQLite adoption without changing app behavior.

## Folder Structure

| Path | Runtime Counterpart | Purpose |
| :--- | :--- | :--- |
| `00_init_pragmas.sql` | — | Enables `WAL`, `busy_timeout = 5000`, `synchronous = NORMAL`, and `foreign_keys = ON`. |
| `tables/01_povezava_nastavitve.sql` | `SharedPreferences` (`srv_*`, `ui_*`) | Singleton host IP/port/PIN, Hotspot SSID/password, and UI theme flags. |
| `tables/02_sodnik_profil.sql` | `sodnik_profil_json` (`SodnikProfil`) | Judge identity, assigned disciplines, and auto-reused compact vector signature. |
| `tables/03_konfiguracija_pravil.sql` | `konfiguracija_pravil_json` (`KonfiguracijaPravil`) | Singleton synced rulebook (Državno vs. Lokalno, Balon/Zasek/Klescenje limits). |
| `tables/04_discipline_katalog.sql` | `DisciplinaInfo.vseDiscipline` | Canonical lookup table seeded with Disciplines I–VI (`obr_letve`..`balon`). |
| `tables/05_tekmovalci_predpomnilnik.sql` | `cached_tekmovalci` (`TekmovalecModel`) | Offline competitor roster, saw specs, compliance gates, and discipline totals. |
| `tables/06_meritveni_zapisniki.sql` | `zgs_zapisniki.json` (`MeritveniZapisnik`) | Signed digital sheets with `client_uuid`, raw `surove_stanje_json`, and signatures. |
| `tables/07_meritve_postavke.sql` | `MeritveniZapisnik.postavkeMeritev` | 1:N tabular measurement and penalty line items. |
| `tables/08_varnostne_kazni.sql` | `VarnostneKazniModel` | 1:1 Preglednica 1 safety gate (`osebna_prva_pomoc`) and 10 penalty rules. |
| `tables/09_cakalna_vrsta_burst.sql` | `cached_queue` (`cakajociRezultati`) | Deduplicated Wi-Fi Burst queue keyed by `client_uuid` + `UNIQUE(tekmovalec_id, disciplina_id)`. |
| `views/99_indexes_and_views.sql` | — | 5 indexes + 2 reporting views (`v_cakajoci_burst`, `v_tekmovalec_napredek`). |
| `schema.sql` | — | Single-file combined DDL executing `00` → `01..09` → `99` in strict dependency order. |

## Entity-Relationship Diagram

```mermaid
erDiagram
    tekmovalci_predpomnilnik ||--o{ meritveni_zapisniki : "1:N (tekmovalec_id)"
    discipline_katalog ||--o{ meritveni_zapisniki : "1:N (disciplina_id)"
    sodnik_profil ||--o{ meritveni_zapisniki : "1:N (sodnik_id)"
    meritveni_zapisniki ||--o{ meritve_postavke : "1:N (zapisnik_id)"
    meritveni_zapisniki ||--|| varnostne_kazni : "1:1 (zapisnik_id)"
    meritveni_zapisniki ||--o{ cakalna_vrsta_burst : "0..N (zapisnik_id)"
    tekmovalci_predpomnilnik ||--o{ cakalna_vrsta_burst : "1:N (tekmovalec_id)"
    discipline_katalog ||--o{ cakalna_vrsta_burst : "1:N (disciplina_id)"
```
