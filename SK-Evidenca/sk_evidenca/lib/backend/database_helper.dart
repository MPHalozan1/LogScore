//**************************************************************************
// SQLite WAL database helper for SK-Evidenca (Desktop Windows/Linux).     *
// Enforces PRAGMA journal_mode = WAL and PRAGMA busy_timeout = 5000 so    *
// concurrent Wi-Fi Burst writes and Live TV reads never trigger database  *
// locking errors, and persists client_uuid idempotency & /prva-pomoc logs.*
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
        version: 1,
        onConfigure: (db) async {
          // Enforce WAL journaling and 5s busy timeout before any table reads/writes
          await db.rawQuery('PRAGMA journal_mode = WAL;');
          await db.rawQuery('PRAGMA busy_timeout = 5000;');
          await db.rawQuery('PRAGMA synchronous = NORMAL;');
          await db.rawQuery('PRAGMA foreign_keys = ON;');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
        },
      ),
    );
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tekmovanja (
        id TEXT PRIMARY KEY,
        datum TEXT NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS predloge_pravil (
        id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS prejeti_zapisniki_uuid (
        client_uuid TEXT PRIMARY KEY,
        tekmovanje_id TEXT NOT NULL,
        tekmovalec_id TEXT NOT NULL,
        disciplina_id TEXT NOT NULL,
        response_json TEXT,
        received_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS prva_pomoc_zapisniki (
        id TEXT PRIMARY KEY,
        client_uuid TEXT UNIQUE,
        tekmovanje_id TEXT NOT NULL,
        tekmovalec_id TEXT NOT NULL,
        startna_st INTEGER NOT NULL DEFAULT 0,
        tekmovalec_ime TEXT NOT NULL DEFAULT '',
        ima_osebno_prvo_pomoc INTEGER NOT NULL DEFAULT 1,
        opravil INTEGER NOT NULL DEFAULT 1,
        tocke INTEGER NOT NULL DEFAULT 0,
        opomba TEXT NOT NULL DEFAULT '',
        ocenjevalec_ime TEXT NOT NULL DEFAULT '',
        ocenjevalec_enota TEXT NOT NULL DEFAULT '',
        podpis_tekmovalca TEXT NOT NULL DEFAULT '',
        podpis_ocenjevalca TEXT NOT NULL DEFAULT '',
        cas_vpisa TEXT NOT NULL
      );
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
    await db.transaction((txn) async {
      await txn.delete('tekmovanja');
      for (final t in list) {
        await txn.insert(
          'tekmovanja',
          {
            'id': t.id,
            'datum': t.datum.toIso8601String(),
            'is_archived': t.isArchived ? 1 : 0,
            'payload_json': jsonEncode(t.toJson()),
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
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
