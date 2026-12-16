//**************************************************************************
// SQLite WAL database helper for SK-Evidenca (Desktop Windows/Linux).     *
// Enforces PRAGMA journal_mode = WAL, busy_timeout = 5000, synchronous =  *
// NORMAL, and foreign_keys = ON. Maintains schema v2 (11 normalized       *
// relational tables, 9 indexes, 3 views matching database/schema.sql)     *
// alongside JSON aggregate snapshots, client_uuid idempotency, and        *
// /prva-pomoc persistence.                                                *
//**************************************************************************

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'models.dart';

class DatabaseHelper {
  static bool _ffiInitialized = false;
  Database? _db;

  bool get isOpen => _db != null && _db!.isOpen;

  static void _ensureFfi() {
    if (_ffiInitialized) return;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    _ffiInitialized = true;
  }

  // Opens either a disk-backed WAL database or an in-memory DB (for unit tests).
  Future<void> open({bool inMemory = false, String? customPath}) async {
    if (isOpen) return;
    _ensureFfi();

    final String dbPath;
    if (inMemory) {
      dbPath = inMemoryDatabasePath;
    } else if (customPath != null && customPath.isNotEmpty) {
      dbPath = customPath;
    } else {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      dbPath = p.join(dir.path, 'logscore_sk_evidenca.db');
    }

    _db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) async {
          // Enforce WAL journaling, 5s busy timeout, and FK constraints before any reads/writes
          await db.rawQuery('PRAGMA journal_mode = WAL;');
          await db.rawQuery('PRAGMA busy_timeout = 5000;');
          await db.rawQuery('PRAGMA synchronous = NORMAL;');
          await db.rawQuery('PRAGMA foreign_keys = ON;');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _createSchema(db);
          if (oldVersion < 2) {
            try {
              await db.execute(
                "ALTER TABLE predloge_pravil ADD COLUMN ime_predloge TEXT NOT NULL DEFAULT '';",
              );
            } catch (_) {
              // Column already exists if created fresh or previously migrated.
            }
          }
        },
      ),
    );
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tekmovanja (
        id TEXT PRIMARY KEY,
        datum TEXT NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS konfiguracije_tekmovanj (
        tekmovanje_id TEXT PRIMARY KEY
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        tip TEXT NOT NULL CHECK (tip IN ('drzavno', 'lokalno')),
        naziv_tekmovanja TEXT NOT NULL,
        organizator TEXT NOT NULL,
        kraj TEXT NOT NULL,
        aktivne_discipline_json TEXT NOT NULL,
        vklopi_oceno_teze_hloda INTEGER NOT NULL DEFAULT 0 CHECK (vklopi_oceno_teze_hloda IN (0, 1)),
        dejanska_teza_hloda_kg REAL NOT NULL DEFAULT 0.0,
        balon_max_cas_sek INTEGER NOT NULL DEFAULT 45 CHECK (balon_max_cas_sek > 0),
        balon_polja_tocke_json TEXT NOT NULL,
        zasek_optimalni_cas_sek INTEGER NOT NULL DEFAULT 90 CHECK (zasek_optimalni_cas_sek > 0),
        zasek_max_cas_sek INTEGER NOT NULL DEFAULT 120 CHECK (zasek_max_cas_sek >= zasek_optimalni_cas_sek),
        klescenje_stevilo_kolickov INTEGER NOT NULL DEFAULT 30 CHECK (klescenje_stevilo_kolickov > 0),
        klescenje_osnovne_tocke INTEGER NOT NULL DEFAULT 200 CHECK (klescenje_osnovne_tocke >= 0),
        stevilo_clanov_ekipe INTEGER NOT NULL DEFAULT 3 CHECK (stevilo_clanov_ekipe > 0),
        locena_gostujoca_konkurenca INTEGER NOT NULL DEFAULT 1 CHECK (locena_gostujoca_konkurenca IN (0, 1)),
        gostujoce_ekipe_json TEXT NOT NULL,
        blokiraj_brez_izjave_ali_prve_pomoci INTEGER NOT NULL DEFAULT 1 CHECK (blokiraj_brez_izjave_ali_prve_pomoci IN (0, 1)),
        verzija_konfiguracije INTEGER NOT NULL DEFAULT 1,
        posodobljeno_ob TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS predloge_pravil (
        id TEXT PRIMARY KEY,
        ime_predloge TEXT NOT NULL DEFAULT '',
        payload_json TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tekmovalci (
        id TEXT PRIMARY KEY,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        startna_st INTEGER NOT NULL DEFAULT 0,
        ime TEXT NOT NULL,
        priimek TEXT NOT NULL,
        ekipa TEXT NOT NULL DEFAULT '',
        kategorija TEXT NOT NULL DEFAULT 'domaciClan',
        datum_rojstva TEXT,
        email TEXT NOT NULL DEFAULT '',
        ice_telefon TEXT NOT NULL DEFAULT '',
        vrsta_dokumenta TEXT NOT NULL DEFAULT 'osebnaIzkaznica',
        stevilka_dokumenta TEXT NOT NULL DEFAULT '',
        identiteta_preverjena INTEGER NOT NULL DEFAULT 0 CHECK (identiteta_preverjena IN (0, 1)),
        ime_popisovalca TEXT NOT NULL DEFAULT '',
        cas_preverjanja_identitete TEXT,
        soglasje_zastopnika INTEGER NOT NULL DEFAULT 0 CHECK (soglasje_zastopnika IN (0, 1)),
        ime_zastopnika TEXT NOT NULL DEFAULT '',
        podpis_zastopnika TEXT NOT NULL DEFAULT '',
        izjava_podpisana INTEGER NOT NULL DEFAULT 0 CHECK (izjava_podpisana IN (0, 1)),
        podpis_izjave TEXT NOT NULL DEFAULT '',
        cas_podpisa_izjave TEXT,
        blokiran_nastop INTEGER NOT NULL DEFAULT 0 CHECK (blokiran_nastop IN (0, 1)),
        obr_letve INTEGER NOT NULL DEFAULT 0,
        komb_rez INTEGER NOT NULL DEFAULT 0,
        prec_rez INTEGER NOT NULL DEFAULT 0,
        zasek INTEGER NOT NULL DEFAULT 0,
        klescenje INTEGER NOT NULL DEFAULT 0,
        balon INTEGER NOT NULL DEFAULT 0,
        cas_obr_letve REAL NOT NULL DEFAULT 0.0,
        cas_komb_rez REAL NOT NULL DEFAULT 0.0,
        cas_prec_rez REAL NOT NULL DEFAULT 0.0,
        cas_zasek REAL NOT NULL DEFAULT 0.0,
        cas_klescenje REAL NOT NULL DEFAULT 0.0,
        cas_balon REAL NOT NULL DEFAULT 0.0,
        ocena_teze_hloda_kg REAL,
        izgubljeno_obracanje_letve INTEGER NOT NULL DEFAULT 0 CHECK (izgubljeno_obracanje_letve IN (0, 1)),
        razlog_izgube_obr_letve TEXT NOT NULL DEFAULT ''
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tehnicni_pregledi_zage (
        tekmovalec_id TEXT PRIMARY KEY
          REFERENCES tekmovalci(id) ON DELETE CASCADE,
        skupina_zage INTEGER NOT NULL DEFAULT 2 CHECK (skupina_zage IN (1, 2)),
        model_zage TEXT NOT NULL DEFAULT '',
        stevilo_matic INTEGER NOT NULL DEFAULT 2 CHECK (stevilo_matic IN (1, 2)),
        ima_prvo_pomoc INTEGER NOT NULL DEFAULT 0 CHECK (ima_prvo_pomoc IN (0, 1)),
        tocke_pregleda_json TEXT NOT NULL,
        stevilo_ok_tock INTEGER NOT NULL DEFAULT 0 CHECK (stevilo_ok_tock BETWEEN 0 AND 20),
        tehnicno_brezhiben INTEGER NOT NULL DEFAULT 0 CHECK (tehnicno_brezhiben IN (0, 1)),
        pregledovalec TEXT NOT NULL DEFAULT '',
        cas_pregleda TEXT,
        opomba TEXT NOT NULL DEFAULT ''
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sodniki_zgs (
        sodnik_id TEXT PRIMARY KEY,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        ime TEXT NOT NULL,
        priimek TEXT NOT NULL,
        enota TEXT NOT NULL DEFAULT 'ZGS',
        vloga TEXT NOT NULL DEFAULT 'Vodja discipline',
        discipline_json TEXT NOT NULL DEFAULT '[]',
        podpis_sodnika TEXT NOT NULL DEFAULT '',
        ip_naslov TEXT NOT NULL DEFAULT '',
        zadnji_ping TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS delavci_redarji (
        id TEXT PRIMARY KEY,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        ime TEXT NOT NULL,
        vloga_pripis TEXT NOT NULL DEFAULT ''
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS zapisniki_disciplin (
        id TEXT PRIMARY KEY,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        tekmovalec_id TEXT NOT NULL
          REFERENCES tekmovalci(id) ON DELETE CASCADE,
        disciplina_id TEXT NOT NULL,
        client_uuid TEXT UNIQUE,
        tocke INTEGER NOT NULL DEFAULT 0,
        cas REAL NOT NULL DEFAULT 0.0,
        stoparica1 REAL,
        stoparica2 REAL,
        meritve_json TEXT NOT NULL DEFAULT '{}',
        kazenske_tocke_json TEXT NOT NULL DEFAULT '[]',
        skupaj_plus INTEGER NOT NULL DEFAULT 0,
        skupaj_minus INTEGER NOT NULL DEFAULT 0,
        izguba_obracanja_letve INTEGER NOT NULL DEFAULT 0 CHECK (izguba_obracanja_letve IN (0, 1)),
        pritozba INTEGER NOT NULL DEFAULT 0 CHECK (pritozba IN (0, 1)),
        opomba TEXT NOT NULL DEFAULT '',
        podpis_tekmovalca TEXT NOT NULL DEFAULT '',
        podpis_sodnika TEXT NOT NULL DEFAULT '',
        sodnik_ime TEXT NOT NULL DEFAULT '',
        sodnik_priimek TEXT NOT NULL DEFAULT '',
        sodnik_enota TEXT NOT NULL DEFAULT '',
        sodnik_vloga TEXT NOT NULL DEFAULT '',
        cas_zakljucka TEXT NOT NULL,
        UNIQUE (tekmovanje_id, tekmovalec_id, disciplina_id)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS prejeti_zapisniki_uuid (
        client_uuid TEXT PRIMARY KEY,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        tekmovalec_id TEXT NOT NULL
          REFERENCES tekmovalci(id) ON DELETE CASCADE,
        disciplina_id TEXT NOT NULL,
        response_json TEXT,
        received_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS prva_pomoc_zapisniki (
        id TEXT PRIMARY KEY,
        client_uuid TEXT UNIQUE,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        tekmovalec_id TEXT NOT NULL
          REFERENCES tekmovalci(id) ON DELETE CASCADE,
        startna_st INTEGER NOT NULL DEFAULT 0,
        tekmovalec_ime TEXT NOT NULL DEFAULT '',
        ima_osebno_prvo_pomoc INTEGER NOT NULL DEFAULT 1 CHECK (ima_osebno_prvo_pomoc IN (0, 1)),
        opravil INTEGER NOT NULL DEFAULT 1 CHECK (opravil IN (0, 1)),
        tocke INTEGER NOT NULL DEFAULT 0,
        opomba TEXT NOT NULL DEFAULT '',
        ocenjevalec_ime TEXT NOT NULL DEFAULT '',
        ocenjevalec_enota TEXT NOT NULL DEFAULT '',
        podpis_tekmovalca TEXT NOT NULL DEFAULT '',
        podpis_ocenjevalca TEXT NOT NULL DEFAULT '',
        cas_vpisa TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS dnevnik_sprememb (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tekmovanje_id TEXT NOT NULL
          REFERENCES tekmovanja(id) ON DELETE CASCADE,
        cas TEXT NOT NULL,
        sporocilo TEXT NOT NULL,
        is_error INTEGER NOT NULL DEFAULT 0 CHECK (is_error IN (0, 1)),
        is_warning INTEGER NOT NULL DEFAULT 0 CHECK (is_warning IN (0, 1))
      );
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tekmovalci_tekmovanje
        ON tekmovalci (tekmovanje_id, startna_st);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tekmovalci_ekipa
        ON tekmovalci (tekmovanje_id, ekipa);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sodniki_tekmovanje
        ON sodniki_zgs (tekmovanje_id);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_delavci_tekmovanje
        ON delavci_redarji (tekmovanje_id);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_zapisniki_tekmovalec
        ON zapisniki_disciplin (tekmovalec_id, disciplina_id);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_uuid_tekmovanje
        ON prejeti_zapisniki_uuid (tekmovanje_id, received_at);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_prva_pomoc_tekmovanje
        ON prva_pomoc_zapisniki (tekmovanje_id, startna_st);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_prva_pomoc_tekmovalec
        ON prva_pomoc_zapisniki (tekmovalec_id);
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_dnevnik_tekmovanje
        ON dnevnik_sprememb (tekmovanje_id, cas);
    ''');

    await db.execute('''
      CREATE VIEW IF NOT EXISTS v_skupna_lestvica AS
      SELECT
        t.tekmovanje_id,
        t.id AS tekmovalec_id,
        t.startna_st,
        t.ime,
        t.priimek,
        t.ekipa,
        t.kategorija,
        CASE WHEN t.izgubljeno_obracanje_letve = 1 THEN 0 ELSE t.obr_letve END AS obr_letve_veljavne,
        t.komb_rez,
        t.prec_rez,
        t.zasek,
        t.klescenje,
        t.balon,
        (CASE WHEN t.izgubljeno_obracanje_letve = 1 THEN 0 ELSE t.obr_letve END
          + t.komb_rez + t.prec_rez + t.zasek + t.klescenje + t.balon) AS skupaj_tocke,
        ROUND(
          t.cas_obr_letve + t.cas_komb_rez + t.cas_prec_rez
          + t.cas_zasek + t.cas_klescenje + t.cas_balon,
          2
        ) AS skupaj_cas,
        COALESCE(tp.ima_prvo_pomoc, 0) AS ima_prvo_pomoc,
        COALESCE(tp.tehnicno_brezhiben, 0) AS tehnicno_brezhiben,
        t.izjava_podpisana,
        t.blokiran_nastop,
        t.izgubljeno_obracanje_letve
      FROM tekmovalci t
      LEFT JOIN tehnicni_pregledi_zage tp
        ON tp.tekmovalec_id = t.id
      ORDER BY skupaj_tocke DESC, t.zasek DESC, t.klescenje DESC, t.startna_st ASC;
    ''');

    await db.execute('''
      CREATE VIEW IF NOT EXISTS v_zapisniki_pregled AS
      SELECT
        z.id,
        z.tekmovanje_id,
        k.naziv_tekmovanja,
        z.tekmovalec_id,
        t.startna_st,
        t.ime || ' ' || t.priimek AS tekmovalec_ime,
        t.ekipa,
        z.disciplina_id,
        z.client_uuid,
        z.tocke,
        z.cas,
        z.skupaj_plus,
        z.skupaj_minus,
        z.izguba_obracanja_letve,
        z.pritozba,
        z.sodnik_ime || ' ' || z.sodnik_priimek AS sodnik_polno_ime,
        z.cas_zakljucka
      FROM zapisniki_disciplin z
      JOIN tekmovalci t
        ON t.id = z.tekmovalec_id
      LEFT JOIN konfiguracije_tekmovanj k
        ON k.tekmovanje_id = z.tekmovanje_id;
    ''');

    await db.execute('''
      CREATE VIEW IF NOT EXISTS v_prva_pomoc_status AS
      SELECT
        t.tekmovanje_id,
        t.id AS tekmovalec_id,
        t.startna_st,
        t.ime || ' ' || t.priimek AS tekmovalec_ime,
        t.ekipa,
        COALESCE(tp.ima_prvo_pomoc, 0) AS tehnicni_pregled_1_pomoc,
        pp.id AS zapisnik_id,
        pp.client_uuid,
        pp.opravil,
        pp.tocke,
        pp.ocenjevalec_ime,
        pp.cas_vpisa
      FROM tekmovalci t
      LEFT JOIN tehnicni_pregledi_zage tp
        ON tp.tekmovalec_id = t.id
      LEFT JOIN prva_pomoc_zapisniki pp
        ON pp.tekmovalec_id = t.id;
    ''');
  }

  Future<List<Tekmovanje>> loadTekmovanja() async {
    final db = _db;
    if (db == null || !db.isOpen) return [];
    final rows = await db.query('tekmovanja', orderBy: 'datum DESC');
    final out = <Tekmovanje>[];
    for (final row in rows) {
      final raw = row['payload_json']?.toString() ?? '';
      if (raw.isEmpty) continue;
      final dec = jsonDecode(raw);
      if (dec is Map) {
        out.add(Tekmovanje.fromJson(Map<String, dynamic>.from(dec)));
      }
    }
    return out;
  }

  Future<void> saveTekmovanja(List<Tekmovanje> list) async {
    final db = _db;
    if (db == null || !db.isOpen) return;
    final now = DateTime.now().toIso8601String();
    final activeIds = list.map((t) => t.id).toList();

    await db.transaction((txn) async {
      // Delete only removed competitions so ON DELETE CASCADE never wipes
      // prejeti_zapisniki_uuid or prva_pomoc_zapisniki for retained matches.
      if (activeIds.isEmpty) {
        await txn.delete('tekmovanja');
        return;
      }
      final compPlaceholders = List.filled(activeIds.length, '?').join(',');
      await txn.delete(
        'tekmovanja',
        where: 'id NOT IN ($compPlaceholders)',
        whereArgs: activeIds,
      );

      for (final t in list) {
        await txn.rawInsert(
          '''
          INSERT INTO tekmovanja (id, datum, is_archived, payload_json, updated_at)
          VALUES (?, ?, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
            datum = excluded.datum,
            is_archived = excluded.is_archived,
            payload_json = excluded.payload_json,
            updated_at = excluded.updated_at
          ''',
          [
            t.id,
            t.datum.toIso8601String(),
            t.isArchived ? 1 : 0,
            jsonEncode(t.toJson()),
            now,
          ],
        );

        final k = t.konfiguracija;
        await txn.rawInsert(
          '''
          INSERT INTO konfiguracije_tekmovanj (
            tekmovanje_id, tip, naziv_tekmovanja, organizator, kraj,
            aktivne_discipline_json, vklopi_oceno_teze_hloda, dejanska_teza_hloda_kg,
            balon_max_cas_sek, balon_polja_tocke_json, zasek_optimalni_cas_sek,
            zasek_max_cas_sek, klescenje_stevilo_kolickov, klescenje_osnovne_tocke,
            stevilo_clanov_ekipe, locena_gostujoca_konkurenca, gostujoce_ekipe_json,
            blokiraj_brez_izjave_ali_prve_pomoci, verzija_konfiguracije, posodobljeno_ob
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(tekmovanje_id) DO UPDATE SET
            tip = excluded.tip,
            naziv_tekmovanja = excluded.naziv_tekmovanja,
            organizator = excluded.organizator,
            kraj = excluded.kraj,
            aktivne_discipline_json = excluded.aktivne_discipline_json,
            vklopi_oceno_teze_hloda = excluded.vklopi_oceno_teze_hloda,
            dejanska_teza_hloda_kg = excluded.dejanska_teza_hloda_kg,
            balon_max_cas_sek = excluded.balon_max_cas_sek,
            balon_polja_tocke_json = excluded.balon_polja_tocke_json,
            zasek_optimalni_cas_sek = excluded.zasek_optimalni_cas_sek,
            zasek_max_cas_sek = excluded.zasek_max_cas_sek,
            klescenje_stevilo_kolickov = excluded.klescenje_stevilo_kolickov,
            klescenje_osnovne_tocke = excluded.klescenje_osnovne_tocke,
            stevilo_clanov_ekipe = excluded.stevilo_clanov_ekipe,
            locena_gostujoca_konkurenca = excluded.locena_gostujoca_konkurenca,
            gostujoce_ekipe_json = excluded.gostujoce_ekipe_json,
            blokiraj_brez_izjave_ali_prve_pomoci = excluded.blokiraj_brez_izjave_ali_prve_pomoci,
            verzija_konfiguracije = excluded.verzija_konfiguracije,
            posodobljeno_ob = excluded.posodobljeno_ob
          ''',
          [
            t.id,
            k.tip.name,
            k.nazivTekmovanja,
            k.organizator,
            k.kraj,
            jsonEncode(k.aktivneDiscipline),
            k.vklopiOcenoTezeHloda ? 1 : 0,
            k.dejanskaTezaHlodaKg,
            k.balonMaxCasSek,
            jsonEncode(k.balonPoljaTocke),
            k.zasekOptimalniCasSek,
            k.zasekMaxCasSek < k.zasekOptimalniCasSek
                ? k.zasekOptimalniCasSek
                : k.zasekMaxCasSek,
            k.klescenjeSteviloKolickov,
            k.klescenjeOsnovneTocke,
            k.steviloClanovEkipe,
            k.locenaGostujocaKonkurenca ? 1 : 0,
            jsonEncode(k.gostujoceEkipe),
            k.blokirajBrezIzjaveAliPrvePomoci ? 1 : 0,
            k.verzijaKonfiguracije,
            k.posodobljenoOb?.toIso8601String(),
          ],
        );

        // Sync ZGS judges
        final judgeIds = t.sodnikiZgs.map((s) => s.sodnikId).toList();
        if (judgeIds.isEmpty) {
          await txn.delete('sodniki_zgs', where: 'tekmovanje_id = ?', whereArgs: [t.id]);
        } else {
          final jPlace = List.filled(judgeIds.length, '?').join(',');
          await txn.delete(
            'sodniki_zgs',
            where: 'tekmovanje_id = ? AND sodnik_id NOT IN ($jPlace)',
            whereArgs: [t.id, ...judgeIds],
          );
          for (final s in t.sodnikiZgs) {
            await txn.rawInsert(
              '''
              INSERT INTO sodniki_zgs (
                sodnik_id, tekmovanje_id, ime, priimek, enota, vloga,
                discipline_json, podpis_sodnika, ip_naslov, zadnji_ping
              ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
              ON CONFLICT(sodnik_id) DO UPDATE SET
                tekmovanje_id = excluded.tekmovanje_id,
                ime = excluded.ime,
                priimek = excluded.priimek,
                enota = excluded.enota,
                vloga = excluded.vloga,
                discipline_json = excluded.discipline_json,
                podpis_sodnika = excluded.podpis_sodnika,
                ip_naslov = excluded.ip_naslov,
                zadnji_ping = excluded.zadnji_ping
              ''',
              [
                s.sodnikId,
                t.id,
                s.ime,
                s.priimek,
                s.enota,
                s.vloga,
                jsonEncode(s.discipline),
                s.podpisBase64,
                s.ipNaslov,
                s.zadnjiPing?.toIso8601String(),
              ],
            );
          }
        }

        // Sync workers / stewards
        await txn.delete('delavci_redarji', where: 'tekmovanje_id = ?', whereArgs: [t.id]);
        for (final d in t.delavci) {
          await txn.insert(
            'delavci_redarji',
            {
              'id': d.id,
              'tekmovanje_id': t.id,
              'ime': d.ime,
              'vloga_pripis': d.vlogaPripis,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        // Sync competitors via targeted delete + upsert so FK children survive
        final compIds = t.tekmovalci.map((c) => c.id).toList();
        if (compIds.isEmpty) {
          await txn.delete('tekmovalci', where: 'tekmovanje_id = ?', whereArgs: [t.id]);
        } else {
          final cPlace = List.filled(compIds.length, '?').join(',');
          await txn.delete(
            'tekmovalci',
            where: 'tekmovanje_id = ? AND id NOT IN ($cPlace)',
            whereArgs: [t.id, ...compIds],
          );
          for (final c in t.tekmovalci) {
            await txn.rawInsert(
              '''
              INSERT INTO tekmovalci (
                id, tekmovanje_id, startna_st, ime, priimek, ekipa, kategorija,
                datum_rojstva, email, ice_telefon, vrsta_dokumenta, stevilka_dokumenta,
                identiteta_preverjena, ime_popisovalca, cas_preverjanja_identitete,
                soglasje_zastopnika, ime_zastopnika, podpis_zastopnika,
                izjava_podpisana, podpis_izjave, cas_podpisa_izjave, blokiran_nastop,
                obr_letve, komb_rez, prec_rez, zasek, klescenje, balon,
                cas_obr_letve, cas_komb_rez, cas_prec_rez, cas_zasek, cas_klescenje, cas_balon,
                ocena_teze_hloda_kg, izgubljeno_obracanje_letve, razlog_izgube_obr_letve
              ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
              ON CONFLICT(id) DO UPDATE SET
                tekmovanje_id = excluded.tekmovanje_id,
                startna_st = excluded.startna_st,
                ime = excluded.ime,
                priimek = excluded.priimek,
                ekipa = excluded.ekipa,
                kategorija = excluded.kategorija,
                datum_rojstva = excluded.datum_rojstva,
                email = excluded.email,
                ice_telefon = excluded.ice_telefon,
                vrsta_dokumenta = excluded.vrsta_dokumenta,
                stevilka_dokumenta = excluded.stevilka_dokumenta,
                identiteta_preverjena = excluded.identiteta_preverjena,
                ime_popisovalca = excluded.ime_popisovalca,
                cas_preverjanja_identitete = excluded.cas_preverjanja_identitete,
                soglasje_zastopnika = excluded.soglasje_zastopnika,
                ime_zastopnika = excluded.ime_zastopnika,
                podpis_zastopnika = excluded.podpis_zastopnika,
                izjava_podpisana = excluded.izjava_podpisana,
                podpis_izjave = excluded.podpis_izjave,
                cas_podpisa_izjave = excluded.cas_podpisa_izjave,
                blokiran_nastop = excluded.blokiran_nastop,
                obr_letve = excluded.obr_letve,
                komb_rez = excluded.komb_rez,
                prec_rez = excluded.prec_rez,
                zasek = excluded.zasek,
                klescenje = excluded.klescenje,
                balon = excluded.balon,
                cas_obr_letve = excluded.cas_obr_letve,
                cas_komb_rez = excluded.cas_komb_rez,
                cas_prec_rez = excluded.cas_prec_rez,
                cas_zasek = excluded.cas_zasek,
                cas_klescenje = excluded.cas_klescenje,
                cas_balon = excluded.cas_balon,
                ocena_teze_hloda_kg = excluded.ocena_teze_hloda_kg,
                izgubljeno_obracanje_letve = excluded.izgubljeno_obracanje_letve,
                razlog_izgube_obr_letve = excluded.razlog_izgube_obr_letve
              ''',
              [
                c.id,
                t.id,
                c.startnaSt,
                c.ime,
                c.priimek,
                c.ekipa,
                c.kategorija.name,
                c.datumRojstva?.toIso8601String(),
                c.email,
                c.iceTelefon,
                c.vrstaDokumenta.name,
                c.stevilkaDokumenta,
                c.identitetaPreverjena ? 1 : 0,
                c.imePopisovalca,
                c.casPreverjanjaIdentitete?.toIso8601String(),
                c.soglasjeZastopnika ? 1 : 0,
                c.imeZastopnika,
                c.podpisZastopnikaBase64,
                c.izjavaPodpisana ? 1 : 0,
                c.podpisIzjaveBase64,
                c.casPodpisaIzjave?.toIso8601String(),
                c.blokiranNastop ? 1 : 0,
                c.obrLetve,
                c.kombRez,
                c.precRez,
                c.zasek,
                c.klescenje,
                c.balon,
                c.casObrLetve,
                c.casKombRez,
                c.casPrecRez,
                c.casZasek,
                c.casKlescenje,
                c.casBalon,
                c.ocenaTezeHlodaKg,
                c.izgubljenoObracanjeLetve ? 1 : 0,
                c.razlogIzgubeObrLetve,
              ],
            );

            final tp = c.tehnicniPregled;
            await txn.rawInsert(
              '''
              INSERT INTO tehnicni_pregledi_zage (
                tekmovalec_id, skupina_zage, model_zage, stevilo_matic,
                ima_prvo_pomoc, tocke_pregleda_json, stevilo_ok_tock,
                tehnicno_brezhiben, pregledovalec, cas_pregleda, opomba
              ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
              ON CONFLICT(tekmovalec_id) DO UPDATE SET
                skupina_zage = excluded.skupina_zage,
                model_zage = excluded.model_zage,
                stevilo_matic = excluded.stevilo_matic,
                ima_prvo_pomoc = excluded.ima_prvo_pomoc,
                tocke_pregleda_json = excluded.tocke_pregleda_json,
                stevilo_ok_tock = excluded.stevilo_ok_tock,
                tehnicno_brezhiben = excluded.tehnicno_brezhiben,
                pregledovalec = excluded.pregledovalec,
                cas_pregleda = excluded.cas_pregleda,
                opomba = excluded.opomba
              ''',
              [
                c.id,
                tp.skupinaZage == 1 ? 1 : 2,
                tp.modelZage,
                tp.steviloMatic == 1 ? 1 : 2,
                tp.imaPrvoPomoc ? 1 : 0,
                jsonEncode(tp.tockePregleda),
                tp.steviloOkTock,
                tp.tehnicnoBrezhiben ? 1 : 0,
                tp.pregledovalec,
                tp.casPregleda?.toIso8601String(),
                tp.opomba,
              ],
            );
          }
        }

        // Sync signed discipline sheets
        await txn.delete('zapisniki_disciplin', where: 'tekmovanje_id = ?', whereArgs: [t.id]);
        final usedSheetUuids = <String>{};
        for (final c in t.tekmovalci) {
          for (final entry in c.zapisniki.entries) {
            final z = entry.value;
            final discId = z.disciplinaId.isNotEmpty ? z.disciplinaId : entry.key;
            final rawUuid = z.clientUuid?.trim() ?? '';
            final uniqueUuid =
                (rawUuid.isNotEmpty && usedSheetUuids.add(rawUuid)) ? rawUuid : null;
            await txn.insert(
              'zapisniki_disciplin',
              {
                'id': '${t.id}_${c.id}_$discId',
                'tekmovanje_id': t.id,
                'tekmovalec_id': c.id,
                'disciplina_id': discId,
                'client_uuid': uniqueUuid,
                'tocke': z.tocke,
                'cas': z.cas,
                'stoparica1': z.stoparica1,
                'stoparica2': z.stoparica2,
                'meritve_json': jsonEncode(z.meritve),
                'kazenske_tocke_json': jsonEncode(z.kazenskeTocke),
                'skupaj_plus': z.skupajPlus,
                'skupaj_minus': z.skupajMinus,
                'izguba_obracanja_letve': z.izgubaObracanjaLetve ? 1 : 0,
                'pritozba': z.pritozba ? 1 : 0,
                'opomba': z.opomba,
                'podpis_tekmovalca': z.podpisTekmovalcaBase64,
                'podpis_sodnika': z.podpisSodnikaBase64,
                'sodnik_ime': z.sodnikIme,
                'sodnik_priimek': z.sodnikPriimek,
                'sodnik_enota': z.sodnikEnota,
                'sodnik_vloga': z.sodnikVloga,
                'cas_zakljucka': z.casZakljucka.toIso8601String(),
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }

        // Sync First Aid station records
        for (final pp in t.prvaPomocZapisniki) {
          final cleanUuid = pp.clientUuid?.trim();
          await txn.rawInsert(
            '''
            INSERT INTO prva_pomoc_zapisniki (
              id, client_uuid, tekmovanje_id, tekmovalec_id, startna_st,
              tekmovalec_ime, ima_osebno_prvo_pomoc, opravil, tocke, opomba,
              ocenjevalec_ime, ocenjevalec_enota, podpis_tekmovalca,
              podpis_ocenjevalca, cas_vpisa
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              client_uuid = excluded.client_uuid,
              tekmovanje_id = excluded.tekmovanje_id,
              tekmovalec_id = excluded.tekmovalec_id,
              startna_st = excluded.startna_st,
              tekmovalec_ime = excluded.tekmovalec_ime,
              ima_osebno_prvo_pomoc = excluded.ima_osebno_prvo_pomoc,
              opravil = excluded.opravil,
              tocke = excluded.tocke,
              opomba = excluded.opomba,
              ocenjevalec_ime = excluded.ocenjevalec_ime,
              ocenjevalec_enota = excluded.ocenjevalec_enota,
              podpis_tekmovalca = excluded.podpis_tekmovalca,
              podpis_ocenjevalca = excluded.podpis_ocenjevalca,
              cas_vpisa = excluded.cas_vpisa
            ''',
            [
              pp.id,
              (cleanUuid != null && cleanUuid.isNotEmpty) ? cleanUuid : null,
              t.id,
              pp.tekmovalecId,
              pp.startnaSt,
              pp.tekmovalecIme,
              pp.imaOsebnoPrvoPomoc ? 1 : 0,
              pp.opravil ? 1 : 0,
              pp.tocke,
              pp.opomba,
              pp.ocenjevalecIme,
              pp.ocenjevalecEnota,
              pp.podpisTekmovalca,
              pp.podpisOcenjevalca,
              pp.casVpisa.toIso8601String(),
            ],
          );
        }

        // Sync competition changelog
        await txn.delete('dnevnik_sprememb', where: 'tekmovanje_id = ?', whereArgs: [t.id]);
        for (final entry in t.dnevnikSpremembe) {
          await txn.insert('dnevnik_sprememb', {
            'tekmovanje_id': t.id,
            'cas': entry.cas.toIso8601String(),
            'sporocilo': entry.sporocilo,
            'is_error': entry.isError ? 1 : 0,
            'is_warning': entry.isWarning ? 1 : 0,
          });
        }
      }
    });
  }

  Future<List<PredlogaPravil>> loadPredloge() async {
    final db = _db;
    if (db == null || !db.isOpen) return [];
    final rows = await db.query('predloge_pravil');
    final out = <PredlogaPravil>[];
    for (final row in rows) {
      final raw = row['payload_json']?.toString() ?? '';
      if (raw.isEmpty) continue;
      final dec = jsonDecode(raw);
      if (dec is Map) {
        out.add(PredlogaPravil.fromJson(Map<String, dynamic>.from(dec)));
      }
    }
    return out;
  }

  Future<void> savePredloge(List<PredlogaPravil> list) async {
    final db = _db;
    if (db == null || !db.isOpen) return;
    await db.transaction((txn) async {
      await txn.delete('predloge_pravil');
      for (final item in list) {
        await txn.insert(
          'predloge_pravil',
          {
            'id': item.id,
            'ime_predloge': item.imePredloge,
            'payload_json': jsonEncode(item.toJson()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<Set<String>> loadAllClientUuids() async {
    final db = _db;
    if (db == null || !db.isOpen) return {};
    final rows = await db.query('prejeti_zapisniki_uuid', columns: ['client_uuid']);
    return rows
        .map((r) => (r['client_uuid'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toSet();
  }

  Future<bool> hasClientUuid(String uuid) async {
    final db = _db;
    if (db == null || !db.isOpen || uuid.trim().isEmpty) return false;
    final rows = await db.query(
      'prejeti_zapisniki_uuid',
      columns: ['client_uuid'],
      where: 'client_uuid = ?',
      whereArgs: [uuid.trim()],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> recordClientUuid({
    required String clientUuid,
    required String tekmovanjeId,
    required String tekmovalecId,
    required String disciplinaId,
    Map<String, dynamic>? responseJson,
  }) async {
    final db = _db;
    final clean = clientUuid.trim();
    if (db == null || !db.isOpen || clean.isEmpty) return;
    await db.insert(
      'prejeti_zapisniki_uuid',
      {
        'client_uuid': clean,
        'tekmovanje_id': tekmovanjeId,
        'tekmovalec_id': tekmovalecId,
        'disciplina_id': disciplinaId,
        'response_json': responseJson != null ? jsonEncode(responseJson) : null,
        'received_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<bool> hasPrvaPomocClientUuid(String uuid) async {
    final db = _db;
    if (db == null || !db.isOpen || uuid.trim().isEmpty) return false;
    final rows = await db.query(
      'prva_pomoc_zapisniki',
      columns: ['id'],
      where: 'client_uuid = ?',
      whereArgs: [uuid.trim()],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> savePrvaPomocZapisnik(
    String tekmovanjeId,
    PrvaPomocZapisnik z,
  ) async {
    final db = _db;
    if (db == null || !db.isOpen) return;
    await db.insert(
      'prva_pomoc_zapisniki',
      {
        'id': z.id,
        'client_uuid': z.clientUuid?.trim().isEmpty == true ? null : z.clientUuid?.trim(),
        'tekmovanje_id': tekmovanjeId,
        'tekmovalec_id': z.tekmovalecId,
        'startna_st': z.startnaSt,
        'tekmovalec_ime': z.tekmovalecIme,
        'ima_osebno_prvo_pomoc': z.imaOsebnoPrvoPomoc ? 1 : 0,
        'opravil': z.opravil ? 1 : 0,
        'tocke': z.tocke,
        'opomba': z.opomba,
        'ocenjevalec_ime': z.ocenjevalecIme,
        'ocenjevalec_enota': z.ocenjevalecEnota,
        'podpis_tekmovalca': z.podpisTekmovalca,
        'podpis_ocenjevalca': z.podpisOcenjevalca,
        'cas_vpisa': z.casVpisa.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
