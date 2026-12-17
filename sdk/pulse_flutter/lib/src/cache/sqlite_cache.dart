import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'filesystem_cache.dart';
import 'pulse_cache.dart';

/// SQLite + filesystem-backed [PulseCache] for mobile (SDK-7, SDK-8, SDK-10).
///
/// SQLite stores manifest metadata, screen index/checksums, eviction metadata,
/// and dismissed banner IDs; screen payloads are stored atomically as files in
/// [cacheDir] via [FilesystemScreenStore].
class SqlitePulseCache implements PulseCache {
  SqlitePulseCache({
    this.maxCacheBytes = PulseCache.defaultMaxCacheBytes,
    this.dbPath,
    this.cacheDir,
    this.databaseFactoryOverride,
  });

  final int maxCacheBytes;
  final String? dbPath;
  final String? cacheDir;
  final DatabaseFactory? databaseFactoryOverride;

  Database? _db;
  FilesystemScreenStore? _fileStore;
  Future<void>? _initFuture;

  @visibleForTesting
  String? get resolvedCacheDir => _fileStore?.rootDirPath;

  Future<Database> _ensureDb() async {
    if (_db != null) return _db!;
    await init();
    return _db!;
  }

  @override
  Future<void> init() {
    if (_db != null) return Future<void>.value();
    final existing = _initFuture;
    if (existing != null) return existing;

    final future = _performInit();
    _initFuture = future;
    future.then(
      (_) {
        if (identical(_initFuture, future)) {
          _initFuture = null;
        }
      },
      onError: (Object _) {
        if (identical(_initFuture, future)) {
          _initFuture = null;
        }
      },
    );
    return future;
  }

  Future<void> _performInit() async {
    final factory = databaseFactoryOverride ?? databaseFactory;
    final resolvedPath =
        dbPath ?? p.join(await factory.getDatabasesPath(), 'pulse_cache.db');

    final bool isTemp =
        cacheDir == null && resolvedPath == inMemoryDatabasePath;
    final String? targetCacheDir =
        cacheDir ??
        (isTemp
            ? null
            : p.join(
                p.dirname(resolvedPath),
                '${p.basenameWithoutExtension(resolvedPath)}_files',
              ));

    final store = createFilesystemScreenStore(
      directoryPath: targetCacheDir,
      isTemporary: isTemp,
    );
    await store.init();

    Database? openedDb;
    try {
      openedDb = await factory.openDatabase(
        resolvedPath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, version) async {
            await _createTables(db);
          },
          onUpgrade: (db, oldVersion, newVersion) async {
            if (oldVersion < 2) {
              await db.execute('DROP TABLE IF EXISTS pulse_screens');
              await _createTables(db);
            }
          },
        ),
      );
      _fileStore = store;
      _db = openedDb;
    } catch (_) {
      await openedDb?.close();
      await store.disposeTemp();
      rethrow;
    }
  }

  Future<void> _createTables(Database db) async {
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
        file_path TEXT NOT NULL,
        checksum TEXT NOT NULL,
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
    final store = _fileStore!;
    final rows = await db.query(
      'pulse_screens',
      where: 'screen_id = ?',
      whereArgs: [screenId],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    final filePath = row['file_path'] as String;
    final checksum = row['checksum'] as String;

    final rawJson = await store.readPayload(
      filePath,
      expectedChecksum: checksum,
    );
    if (rawJson == null) {
      // Missing or corrupted file: remove stale metadata and corrupted file safely.
      await db.delete(
        'pulse_screens',
        where: 'screen_id = ?',
        whereArgs: [screenId],
      );
      await store.deleteFile(filePath);
      return null;
    }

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
      rawJson: rawJson,
      byteSize: row['byte_size'] as int,
      updatedAtMs: row['updated_at'] as int,
      lastAccessedAtMs: now,
    );
  }

  @override
  Future<void> putScreen(CachedScreen screen) async {
    final db = await _ensureDb();
    final store = _fileStore!;

    final existingRows = await db.query(
      'pulse_screens',
      columns: ['file_path'],
      where: 'screen_id = ?',
      whereArgs: [screen.screenId],
      limit: 1,
    );
    final oldFilePath = existingRows.isNotEmpty
        ? existingRows.first['file_path'] as String?
        : null;

    // Write payload atomically to a fresh file so failed updates never touch
    // the previous last-known-good file or SQLite row.
    final ref = await store.writePayload(screen.screenId, screen.rawJson);

    try {
      await db.insert('pulse_screens', {
        'screen_id': screen.screenId,
        'release_id': screen.releaseId,
        'etag': screen.etag,
        'file_path': ref.relativePath,
        'checksum': ref.checksum,
        'byte_size': screen.byteSize,
        'updated_at': screen.updatedAtMs,
        'last_accessed_at': screen.lastAccessedAtMs,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (_) {
      await store.deleteFile(ref.relativePath);
      rethrow;
    }

    if (oldFilePath != null && oldFilePath != ref.relativePath) {
      await store.deleteFile(oldFilePath);
    }

    await _evictIfNeeded(db, store, protectedScreenId: screen.screenId);
  }

  Future<void> _evictIfNeeded(
    Database db,
    FilesystemScreenStore store, {
    required String protectedScreenId,
  }) async {
    final sumRows = await db.rawQuery(
      'SELECT COALESCE(SUM(byte_size), 0) AS total FROM pulse_screens',
    );
    var total = (sumRows.first['total'] as num?)?.toInt() ?? 0;
    if (total <= maxCacheBytes) return;

    final rows = await db.query(
      'pulse_screens',
      columns: ['screen_id', 'byte_size', 'file_path'],
      orderBy: 'last_accessed_at ASC, updated_at ASC',
    );
    for (final row in rows) {
      if (total <= maxCacheBytes) break;
      final id = row['screen_id'] as String;
      if (id == protectedScreenId) continue;
      final bytes = (row['byte_size'] as num).toInt();
      final filePath = row['file_path'] as String?;
      await db.delete('pulse_screens', where: 'screen_id = ?', whereArgs: [id]);
      if (filePath != null) {
        await store.deleteFile(filePath);
      }
      total -= bytes;
    }
  }

  @visibleForTesting
  Future<String?> debugScreenFilePath(String screenId) async {
    final db = await _ensureDb();
    final rows = await db.query(
      'pulse_screens',
      columns: ['file_path'],
      where: 'screen_id = ?',
      whereArgs: [screenId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final rel = rows.first['file_path'] as String;
    return _fileStore!.resolveFilePath(rel);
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
    await _fileStore?.clearAll();
  }

  @override
  Future<void> close() async {
    try {
      await _initFuture;
    } catch (_) {}
    await _db?.close();
    _db = null;
    _initFuture = null;
    await _fileStore?.disposeTemp();
    _fileStore = null;
  }
}
