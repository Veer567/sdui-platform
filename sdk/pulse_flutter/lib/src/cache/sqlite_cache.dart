import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'pulse_cache.dart';

/// SQLite-backed [PulseCache] for mobile (SDK-7, SDK-8, SDK-10).
class SqlitePulseCache implements PulseCache {
  SqlitePulseCache({
    this.maxCacheBytes = PulseCache.defaultMaxCacheBytes,
    this.dbPath,
    this.databaseFactoryOverride,
  });

  final int maxCacheBytes;
  final String? dbPath;
  final DatabaseFactory? databaseFactoryOverride;

  Database? _db;

  Future<Database> _ensureDb() async {
    if (_db != null) return _db!;
    await init();
    return _db!;
  }

  @override
  Future<void> init() async {
    if (_db != null) return;
    final factory = databaseFactoryOverride ?? databaseFactory;
    final resolvedPath =
        dbPath ?? p.join(await factory.getDatabasesPath(), 'pulse_cache.db');

    _db = await factory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS pulse_manifest (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              release_id TEXT,
              etag TEXT,
              raw_json TEXT NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS pulse_screens (
              screen_id TEXT PRIMARY KEY,
              release_id TEXT,
              etag TEXT,
              raw_json TEXT NOT NULL,
              byte_size INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              last_accessed_at INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS pulse_dismissed_banners (
              banner_id TEXT PRIMARY KEY,
              dismissed_at INTEGER NOT NULL
            )
          ''');
        },
      ),
    );
  }

  @override
  Future<CachedManifest?> getManifest() async {
    final db = await _ensureDb();
    final rows = await db.query('pulse_manifest', where: 'id = 1', limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return CachedManifest(
      releaseId: row['release_id'] as String?,
      etag: row['etag'] as String?,
      rawJson: row['raw_json'] as String,
      updatedAtMs: row['updated_at'] as int,
    );
  }

  @override
  Future<void> putManifest(CachedManifest manifest) async {
    final db = await _ensureDb();
    await db.insert('pulse_manifest', {
      'id': 1,
      'release_id': manifest.releaseId,
      'etag': manifest.etag,
      'raw_json': manifest.rawJson,
      'updated_at': manifest.updatedAtMs,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<CachedScreen?> getScreen(String screenId) async {
    final db = await _ensureDb();
    final rows = await db.query(
      'pulse_screens',
      where: 'screen_id = ?',
      whereArgs: [screenId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.update(
      'pulse_screens',
      {'last_accessed_at': now},
      where: 'screen_id = ?',
      whereArgs: [screenId],
    );
    return CachedScreen(
      screenId: row['screen_id'] as String,
      releaseId: row['release_id'] as String?,
      etag: row['etag'] as String?,
      rawJson: row['raw_json'] as String,
      byteSize: row['byte_size'] as int,
      updatedAtMs: row['updated_at'] as int,
      lastAccessedAtMs: now,
    );
  }

  @override
  Future<void> putScreen(CachedScreen screen) async {
    final db = await _ensureDb();
    await db.insert('pulse_screens', {
      'screen_id': screen.screenId,
      'release_id': screen.releaseId,
      'etag': screen.etag,
      'raw_json': screen.rawJson,
      'byte_size': screen.byteSize,
      'updated_at': screen.updatedAtMs,
      'last_accessed_at': screen.lastAccessedAtMs,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _evictIfNeeded(db, protectedScreenId: screen.screenId);
  }

  Future<void> _evictIfNeeded(
    Database db, {
    required String protectedScreenId,
  }) async {
    final sumRows = await db.rawQuery(
      'SELECT COALESCE(SUM(byte_size), 0) AS total FROM pulse_screens',
    );
    var total = (sumRows.first['total'] as num?)?.toInt() ?? 0;
    if (total <= maxCacheBytes) return;

    final rows = await db.query(
      'pulse_screens',
      columns: ['screen_id', 'byte_size'],
      orderBy: 'last_accessed_at ASC',
    );
    for (final row in rows) {
      if (total <= maxCacheBytes) break;
      final id = row['screen_id'] as String;
      final bytes = (row['byte_size'] as num).toInt();
      if (id == protectedScreenId && rows.length == 1) break;
      await db.delete('pulse_screens', where: 'screen_id = ?', whereArgs: [id]);
      total -= bytes;
    }
  }

  @override
  Future<Set<String>> getDismissedBanners() async {
    final db = await _ensureDb();
    final rows = await db.query(
      'pulse_dismissed_banners',
      columns: ['banner_id'],
    );
    return rows.map((r) => r['banner_id'] as String).toSet();
  }

  @override
  Future<void> markBannerDismissed(String bannerId) async {
    final db = await _ensureDb();
    await db.insert('pulse_dismissed_banners', {
      'banner_id': bannerId,
      'dismissed_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> clear() async {
    final db = await _ensureDb();
    await db.delete('pulse_manifest');
    await db.delete('pulse_screens');
    await db.delete('pulse_dismissed_banners');
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
