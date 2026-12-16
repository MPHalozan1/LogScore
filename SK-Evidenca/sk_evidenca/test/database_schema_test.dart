//**************
// test/database_schema_test.dart *
// Preizkus SQL skript v SK-Evidenca/database/ in ZGS-Sodnik/database/ ter *
// polne v2 relacijske shrambe v DatabaseHelper (SQLite WAL + FK CASCADE). *
//**************

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gozdarska_evidenca/backend.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Splits a SQL file into executable statements after stripping `--` line comments.
List<String> _splitSqlStatements(String rawSql) {
  final cleanedLines = rawSql
      .split('\n')
      .map((line) {
        final trimmed = line.trim();
        if (trimmed.startsWith('--')) return '';
        return line;
      })
      .join('\n');

  return cleanedLines
      .split(';')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

Future<void> _execSqlFile(Database db, File file) async {
  final raw = await file.readAsString();
  for (final stmt in _splitSqlStatements(raw)) {
    if (stmt.toUpperCase().startsWith('PRAGMA')) {
      await db.rawQuery('$stmt;');
    } else {
      await db.execute('$stmt;');
    }
  }
}

Future<Database> _openMemoryDbWithFolder(Directory dbDir) async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  final pragmas = File(p.join(dbDir.path, '00_init_pragmas.sql'));
  expect(pragmas.existsSync(), true, reason: 'Missing ${pragmas.path}');
  await _execSqlFile(db, pragmas);

  final tablesDir = Directory(p.join(dbDir.path, 'tables'));
  final tableFiles = tablesDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  expect(tableFiles.isNotEmpty, true);
  for (final f in tableFiles) {
    await _execSqlFile(db, f);
  }

  final viewsFile = File(p.join(dbDir.path, 'views', '99_indexes_and_views.sql'));
  expect(viewsFile.existsSync(), true, reason: 'Missing ${viewsFile.path}');
  await _execSqlFile(db, viewsFile);
  return db;
}

void main() {
  test('SK-Evidenca modular database/ SQL files & schema.sql run cleanly with FK CASCADE', () async {
    final skDbDir = Directory(p.join(Directory.current.path, 'database'));
    expect(skDbDir.existsSync(), true);

    final db = await _openMemoryDbWithFolder(skDbDir);
    try {
      final objects = await db.rawQuery(
        "SELECT name, type FROM sqlite_master WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite_%';",
      );
      final tables = objects.where((r) => r['type'] == 'table').map((r) => r['name']).toSet();
      final views = objects.where((r) => r['type'] == 'view').map((r) => r['name']).toSet();

      expect(tables, containsAll([
        'tekmovanja',
        'konfiguracije_tekmovanj',
        'predloge_pravil',
        'tekmovalci',
        'tehnicni_pregledi_zage',
        'sodniki_zgs',
        'delavci_redarji',
        'zapisniki_disciplin',
        'prejeti_zapisniki_uuid',
        'prva_pomoc_zapisniki',
        'dnevnik_sprememb',
      ]));
      expect(views, containsAll([
        'v_skupna_lestvica',
        'v_zapisniki_pregled',
        'v_prva_pomoc_status',
      ]));

      await db.insert('tekmovanja', {
        'id': 'comp-1',
        'datum': '2026-06-15T08:00:00.000',
        'is_archived': 0,
        'payload_json': '{}',
        'updated_at': '2026-06-15T08:00:00.000',
      });
      await db.insert('konfiguracije_tekmovanj', {
        'tekmovanje_id': 'comp-1',
        'tip': 'drzavno',
        'naziv_tekmovanja': 'Državno 2026',
        'organizator': 'ZGS',
        'kraj': 'Žetale',
        'aktivne_discipline_json': '{}',
        'balon_polja_tocke_json': '[45,30,20,10,5]',
        'gostujoce_ekipe_json': '["SIDG"]',
      });
      await db.insert('tekmovalci', {
        'id': 'tek-1',
        'tekmovanje_id': 'comp-1',
        'startna_st': 1,
        'ime': 'Luka',
        'priimek': 'Kovač',
        'ekipa': 'SK Žetalanec',
        'obr_letve': 130,
        'komb_rez': 180,
      });
      await db.insert('tehnicni_pregledi_zage', {
        'tekmovalec_id': 'tek-1',
        'skupina_zage': 2,
        'stevilo_matic': 2,
        'ima_prvo_pomoc': 1,
        'tocke_pregleda_json': '[]',
        'stevilo_ok_tock': 20,
        'tehnicno_brezhiben': 1,
      });
      await db.insert('sodniki_zgs', {
        'sodnik_id': 'sod-1',
        'tekmovanje_id': 'comp-1',
        'ime': 'Anton',
        'priimek': 'Bedenik',
      });
      await db.insert('delavci_redarji', {
        'id': 'del-1',
        'tekmovanje_id': 'comp-1',
        'ime': 'Marko Redar',
      });
      await db.insert('zapisniki_disciplin', {
        'id': 'comp-1_tek-1_komb_rez',
        'tekmovanje_id': 'comp-1',
        'tekmovalec_id': 'tek-1',
        'disciplina_id': 'komb_rez',
        'client_uuid': 'uuid-sheet-1',
        'tocke': 180,
        'cas': 24.5,
        'cas_zakljucka': '2026-06-15T10:00:00.000',
      });
      await db.insert('prejeti_zapisniki_uuid', {
        'client_uuid': 'uuid-sheet-1',
        'tekmovanje_id': 'comp-1',
        'tekmovalec_id': 'tek-1',
        'disciplina_id': 'komb_rez',
        'received_at': '2026-06-15T10:00:01.000',
      });
      await db.insert('prva_pomoc_zapisniki', {
        'id': 'pp-1',
        'client_uuid': 'uuid-pp-1',
        'tekmovanje_id': 'comp-1',
        'tekmovalec_id': 'tek-1',
        'startna_st': 1,
        'tekmovalec_ime': 'Luka Kovač',
        'tocke': 20,
        'cas_vpisa': '2026-06-15T09:00:00.000',
      });
      await db.insert('dnevnik_sprememb', {
        'tekmovanje_id': 'comp-1',
        'cas': '2026-06-15T10:00:01.000',
        'sporocilo': 'Test event',
      });

      final ladder = await db.query('v_skupna_lestvica');
      expect(ladder.length, 1);
      expect(ladder.first['skupaj_tocke'], 310);

      final sheetsView = await db.query('v_zapisniki_pregled');
      expect(sheetsView.length, 1);
      expect(sheetsView.first['naziv_tekmovanja'], 'Državno 2026');

      final ppView = await db.query('v_prva_pomoc_status');
      expect(ppView.length, 1);
      expect(ppView.first['tocke'], 20);

      // Verify ON DELETE CASCADE removes all child records
      await db.delete('tekmovanja', where: 'id = ?', whereArgs: ['comp-1']);
      expect(await db.query('tekmovalci'), isEmpty);
      expect(await db.query('zapisniki_disciplin'), isEmpty);
      expect(await db.query('prejeti_zapisniki_uuid'), isEmpty);
      expect(await db.query('prva_pomoc_zapisniki'), isEmpty);
      expect(await db.query('dnevnik_sprememb'), isEmpty);
    } finally {
      await db.close();
    }

    // Also verify master schema.sql executes cleanly from scratch
    final masterDb = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    try {
      await _execSqlFile(masterDb, File(p.join(skDbDir.path, 'schema.sql')));
      final masterTables = await masterDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';",
      );
      expect(masterTables.length, 11);
    } finally {
      await masterDb.close();
    }
  });

  test('ZGS-Sodnik modular database/ SQL files & schema.sql run cleanly with seeds and constraints', () async {
    final zgsDbDir = Directory(
      p.normalize(p.join(Directory.current.path, '..', '..', 'ZGS-Sodnik', 'zgs_sodnik', 'database')),
    );
    expect(zgsDbDir.existsSync(), true, reason: 'Missing ${zgsDbDir.path}');

    final db = await _openMemoryDbWithFolder(zgsDbDir);
    try {
      final objects = await db.rawQuery(
        "SELECT name, type FROM sqlite_master WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite_%';",
      );
      final tables = objects.where((r) => r['type'] == 'table').map((r) => r['name']).toSet();
      final views = objects.where((r) => r['type'] == 'view').map((r) => r['name']).toSet();

      expect(tables, containsAll([
        'povezava_nastavitve',
        'sodnik_profil',
        'konfiguracija_pravil',
        'discipline_katalog',
        'tekmovalci_predpomnilnik',
        'meritveni_zapisniki',
        'meritve_postavke',
        'varnostne_kazni',
        'cakalna_vrsta_burst',
      ]));
      expect(views, containsAll(['v_cakajoci_burst', 'v_tekmovalec_napredek']));

      final katalog = await db.query('discipline_katalog', orderBy: 'vrstni_red ASC');
      expect(katalog.length, 6);
      expect(katalog.first['id'], 'obr_letve');
      expect(katalog.last['id'], 'balon');

      await db.insert('povezava_nastavitve', {
        'id': 1,
        'wifi_ssid': 'LogScore-AP',
        'updated_at': '2026-06-15T07:30:00.000',
      });
      await db.insert('sodnik_profil', {
        'sodnik_id': 'sod-1',
        'ime': 'Anton',
        'priimek': 'Černe',
        'enota': 'ZGS KE Postojna',
        'updated_at': '2026-06-15T07:30:00.000',
      });
      await db.insert('konfiguracija_pravil', {
        'id': 1,
        'synced_at': '2026-06-15T07:31:00.000',
      });
      await db.insert('tekmovalci_predpomnilnik', {
        'id': 'tek-7',
        'startna_st': 7,
        'ime': 'Luka',
        'priimek': 'Kovač',
        'ekipa': 'SK Žetalanec',
        'synced_at': '2026-06-15T07:31:00.000',
      });
      await db.insert('meritveni_zapisniki', {
        'id_zapisnika': 'zap-1',
        'client_uuid': 'burst-uuid-7',
        'tekmovalec_id': 'tek-7',
        'disciplina_id': 'komb_rez',
        'sodnik_id': 'sod-1',
        'startna_st': 7,
        'ime_tekmovalca': 'Luka',
        'priimek_tekmovalca': 'Kovač',
        'zapisnik_oznaka': 'Zapisnik II',
        'disciplina_naziv': 'Kombinirani rez',
        'skupaj_tock': 184,
        'casovni_zig_iso': '2026-06-15T10:15:00.000',
        'sinhronizirano': 0,
      });
      await db.insert('meritve_postavke', {
        'zapisnik_id': 'zap-1',
        'vrstni_red': 1,
        'zaporedna_st': '1.',
        'naziv': 'Čas reza',
        'enota': 's',
        'rezultat_opis': '23,10 s',
        'tocke_plus': 54,
      });
      await db.insert('varnostne_kazni', {
        'zapisnik_id': 'zap-1',
        'osebna_prva_pomoc': 1,
      });
      await db.insert('cakalna_vrsta_burst', {
        'client_uuid': 'burst-uuid-7',
        'zapisnik_id': 'zap-1',
        'tekmovalec_id': 'tek-7',
        'disciplina_id': 'komb_rez',
        'payload_json': '{}',
        'ustvarjeno_ob': '2026-06-15T10:15:01.000',
      });

      final burstView = await db.query('v_cakajoci_burst');
      expect(burstView.length, 1);
      expect(burstView.first['rimska_stevilka'], 'II');

      final progressView = await db.query('v_tekmovalec_napredek');
      expect(progressView.length, 1);
      expect(progressView.first['caka_na_burst'], 1);

      // Verify UNIQUE(tekmovalec_id, disciplina_id) on cakalna_vrsta_burst
      expect(
        () => db.insert('cakalna_vrsta_burst', {
          'client_uuid': 'burst-uuid-7-dup',
          'tekmovalec_id': 'tek-7',
          'disciplina_id': 'komb_rez',
          'payload_json': '{}',
          'ustvarjeno_ob': '2026-06-15T10:16:00.000',
        }),
        throwsException,
      );

      // Verify ON DELETE CASCADE removes child lines & queue when competitor deleted
      await db.delete('tekmovalci_predpomnilnik', where: 'id = ?', whereArgs: ['tek-7']);
      expect(await db.query('meritveni_zapisniki'), isEmpty);
      expect(await db.query('meritve_postavke'), isEmpty);
      expect(await db.query('varnostne_kazni'), isEmpty);
      expect(await db.query('cakalna_vrsta_burst'), isEmpty);
    } finally {
      await db.close();
    }

    final masterDb = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    try {
      await _execSqlFile(masterDb, File(p.join(zgsDbDir.path, 'schema.sql')));
      final masterTables = await masterDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';",
      );
      expect(masterTables.length, 9);
    } finally {
      await masterDb.close();
    }
  });

  test('DatabaseHelper v2 populates normalized tables and preserves UUIDs across saves', () async {
    final helper = DatabaseHelper();
    await helper.open(inMemory: true);
    try {
      final comp = Tekmovanje(
        id: 'tekma-v2',
        datum: DateTime(2026, 6, 20),
        konfiguracija: KonfiguracijaTekmovanja.drzavno(naziv: 'Državno V2'),
        sodnikiZgs: [
          SodnikZGS(
            sodnikId: 'sod-v2',
            ime: 'Ana',
            priimek: 'Kralj',
            discipline: ['zasek'],
          ),
        ],
        delavci: [Oseba(id: 'del-v2', ime: 'Janez Redar', vlogaPripis: 'Redar')],
        tekmovalci: [
          Tekmovalec(
            id: 'c-1',
            startnaSt: 1,
            ime: 'Luka',
            priimek: 'Kovač',
            ekipa: 'EKIPA 1',
            izjavaPodpisana: true,
            kombRez: 184,
            casKombRez: 23.1,
            tehnicniPregled: TehnicniPregledZage(
              skupinaZage: 2,
              steviloMatic: 2,
              imaPrvoPomoc: true,
              tockePregleda: List<bool>.filled(20, true),
            ),
            zapisniki: {
              'komb_rez': ZapisnikDiscipline(
                disciplinaId: 'komb_rez',
                clientUuid: 'uuid-v2-1',
                tocke: 184,
                cas: 23.1,
                sodnikIme: 'Ana',
                sodnikPriimek: 'Kralj',
              ),
            },
          ),
        ],
        prvaPomocZapisniki: [
          PrvaPomocZapisnik(
            id: 'pp-v2',
            clientUuid: 'pp-uuid-v2',
            tekmovalecId: 'c-1',
            startnaSt: 1,
            tekmovalecIme: 'Luka Kovač',
            tocke: 20,
          ),
        ],
        dnevnikSpremembe: [
          DnevnikVnosa(cas: DateTime(2026, 6, 20, 9), sporocilo: 'Začetek tekme'),
        ],
      );

      await helper.saveTekmovanja([comp]);
      await helper.recordClientUuid(
        clientUuid: 'uuid-v2-1',
        tekmovanjeId: 'tekma-v2',
        tekmovalecId: 'c-1',
        disciplinaId: 'komb_rez',
      );

      // Re-saving competitions must NOT wipe prejeti_zapisniki_uuid via cascade
      await helper.saveTekmovanja([comp]);
      expect(await helper.hasClientUuid('uuid-v2-1'), true);
      expect(await helper.hasPrvaPomocClientUuid('pp-uuid-v2'), true);

      final loaded = await helper.loadTekmovanja();
      expect(loaded.length, 1);
      expect(loaded.first.konfiguracija.nazivTekmovanja, 'Državno V2');
      expect(loaded.first.tekmovalci.first.zapisniki['komb_rez']?.tocke, 184);
    } finally {
      await helper.close();
    }
  });
}
