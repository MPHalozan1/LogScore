# SK-Evidenca Relational Database (`logscore_sk_evidenca.db`)

Modular SQLite 3 WAL schema for the **SK-Evidenca** desktop competition host (`lib/backend/database_helper.dart` v2).

## Folder Structure

| Path | Purpose |
| :--- | :--- |
| `00_init_pragmas.sql` | Enables `WAL` journaling, `busy_timeout = 5000`, `synchronous = NORMAL`, and `foreign_keys = ON`. |
| `tables/01_tekmovanja.sql` | Root competition aggregate (`tekmovanja`). |
| `tables/02_konfiguracije_tekmovanj.sql` | 1:1 rulebook configuration (`drzavno` vs. `lokalno`, Balon/Zasek/Klescenje limits, version). |
| `tables/03_predloge_pravil.sql` | Reusable rule templates (`predloge_pravil`). |
| `tables/04_tekmovalci.sql` | 1:N registered competitors, ID checks, minor consent, liability signature, scores & times. |
| `tables/05_tehnicni_pregledi_zage.sql` | 1:1 20-point Preglednica 2 chainsaw inspection & personal First Aid flag. |
| `tables/06_sodniki_zgs.sql` | 1:N official ZGS judges, assigned disciplines, compact vector signatures, IP/ping status. |
| `tables/07_delavci_redarji.sql` | 1:N competition workers and stewards. |
| `tables/08_zapisniki_disciplin.sql` | 1:N signed discipline scoring sheets (I–VI) with `UNIQUE (tekmovanje_id, tekmovalec_id, disciplina_id)`. |
| `tables/09_prejeti_zapisniki_uuid.sql` | Wi-Fi Burst `client_uuid` idempotency ledger (`POST /api/rezultat`). |
| `tables/10_prva_pomoc_zapisniki.sql` | Offline `/prva-pomoc` station submissions (`POST /api/prva-pomoc`) with `client_uuid`. |
| `tables/11_dnevnik_sprememb.sql` | 1:N competition audit & forfeiture changelog. |
| `views/99_indexes_and_views.sql` | 9 foreign-key/lookup indexes + 3 read-only views (`v_skupna_lestvica`, `v_zapisniki_pregled`, `v_prva_pomoc_status`). |
| `schema.sql` | Single-file combined DDL executing `00` → `01..11` → `99` in strict dependency order. |

## Execution Order

Run `00_init_pragmas.sql` first, then `tables/01_*.sql` through `tables/11_*.sql` in numeric order, then `views/99_indexes_and_views.sql` (or run `schema.sql` directly).

## Entity-Relationship Diagram

```mermaid
erDiagram
    tekmovanja ||--|| konfiguracije_tekmovanj : "1:1 (tekmovanje_id)"
    tekmovanja ||--o{ tekmovalci : "1:N (tekmovanje_id)"
    tekmovanja ||--o{ sodniki_zgs : "1:N (tekmovanje_id)"
    tekmovanja ||--o{ delavci_redarji : "1:N (tekmovanje_id)"
    tekmovanja ||--o{ zapisniki_disciplin : "1:N (tekmovanje_id)"
    tekmovanja ||--o{ prejeti_zapisniki_uuid : "1:N (tekmovanje_id)"
    tekmovanja ||--o{ prva_pomoc_zapisniki : "1:N (tekmovanje_id)"
    tekmovanja ||--o{ dnevnik_sprememb : "1:N (tekmovanje_id)"
    tekmovalci ||--|| tehnicni_pregledi_zage : "1:1 (tekmovalec_id)"
    tekmovalci ||--o{ zapisniki_disciplin : "1:N (tekmovalec_id)"
    tekmovalci ||--o{ prejeti_zapisniki_uuid : "1:N (tekmovalec_id)"
    tekmovalci ||--o{ prva_pomoc_zapisniki : "1:N (tekmovalec_id)"
```
