import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:pulse_flutter/pulse_flutter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String _screenJson(String screenId, String textValue) => jsonEncode({
  'schemaVersion': 1,
  'screenId': screenId,
  'root': {
    'id': 'root-$screenId',
    'type': 'text',
    'props': {'value': textValue},
  },
});

String _manifestJson(
  String releaseId,
  List<String> slugs, {
  Map<String, dynamic>? tokenSet,
}) => jsonEncode({
  'releaseId': releaseId,
  'tokenSetVersion': 1,
  'tokenSet':
      tokenSet ??
      {
        'colors': {'color.primary': '#1A73E8'},
        'typography': {
          'text.body': {'fontSize': 15},
        },
        'spacing': {'space.md': 16},
      },
  'screens': [
    for (final s in slugs) {'screenId': s, 'version': 1, 'minSdk': '1.0.0'},
  ],
});

class _ControllableCache implements PulseCache {
  _ControllableCache({
    this.initFuture,
    this.getManifestFuture,
    this.failInitCount = 0,
  });

  final Future<void> Function()? initFuture;
  final Future<CachedManifest?> Function()? getManifestFuture;
  int failInitCount;
  int initCalls = 0;

  final MemoryPulseCache _inner = MemoryPulseCache();

  @override
  Future<void> init() async {
    initCalls++;
    if (initFuture != null) {
      await initFuture!();
    }
    if (failInitCount > 0) {
      failInitCount--;
      throw StateError('Simulated cache init failure');
    }
    await _inner.init();
  }

  @override
  Future<CachedManifest?> getManifest() async {
    if (getManifestFuture != null) {
      return getManifestFuture!();
    }
    return _inner.getManifest();
  }

  @override
  Future<void> putManifest(CachedManifest manifest) =>
      _inner.putManifest(manifest);

  @override
  Future<CachedScreen?> getScreen(String screenId) =>
      _inner.getScreen(screenId);

  @override
  Future<void> putScreen(CachedScreen screen) => _inner.putScreen(screen);

  @override
  Future<Set<String>> getDismissedBanners() => _inner.getDismissedBanners();

  @override
  Future<void> markBannerDismissed(String bannerId) =>
      _inner.markBannerDismissed(bannerId);

  @override
  Future<void> clear() => _inner.clear();

  @override
  Future<void> close() => _inner.close();
}

void main() {
  sqfliteFfiInit();

  tearDown(Pulse.reset);

  group('SqlitePulseCache + Filesystem (SDK-7, SDK-10, O-07)', () {
    test(
      'persists manifest, screens, dismissed banners, and evicts LRU',
      () async {
        final cache = SqlitePulseCache(
          maxCacheBytes: 40,
          dbPath: inMemoryDatabasePath,
          databaseFactoryOverride: databaseFactoryFfi,
        );
        await cache.init();

        await cache.putManifest(
          const CachedManifest(
            releaseId: 'rel-1',
            etag: '"m1"',
            rawJson: '{}',
            updatedAtMs: 1,
          ),
        );
        expect((await cache.getManifest())?.releaseId, equals('rel-1'));

        await cache.putScreen(
          const CachedScreen(
            screenId: 's1',
            releaseId: 'rel-1',
            etag: '"e1"',
            rawJson: '1234567890123456789012345', // 25 bytes
            byteSize: 25,
            updatedAtMs: 1,
            lastAccessedAtMs: 100,
          ),
        );
        final s1Path = await cache.debugScreenFilePath('s1');
        expect(s1Path, isNotNull);
        expect(File(s1Path!).existsSync(), isTrue);

        await cache.putScreen(
          const CachedScreen(
            screenId: 's2',
            releaseId: 'rel-1',
            etag: '"e2"',
            rawJson:
                '1234567890123456789012345', // 25 bytes -> triggers eviction of s1
            byteSize: 25,
            updatedAtMs: 2,
            lastAccessedAtMs: 200,
          ),
        );

        expect(await cache.getScreen('s1'), isNull);
        expect(File(s1Path).existsSync(), isFalse);
        expect(await cache.getScreen('s2'), isNotNull);

        await cache.markBannerDismissed('banner-1');
        expect(await cache.getDismissedBanners(), equals({'banner-1'}));

        await cache.close();
      },
    );

    test(
      'persists across close and reopen, handles missing/corrupted files and clear()',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('pulse_sqlite_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        final dbPath = p.join(tempDir.path, 'pulse.db');
        final filesDir = p.join(tempDir.path, 'files');

        final cache1 = SqlitePulseCache(
          dbPath: dbPath,
          cacheDir: filesDir,
          databaseFactoryOverride: databaseFactoryFfi,
        );
        await cache1.init();

        final homeJson = _screenJson('home', 'Persisted Home');
        await cache1.putManifest(
          CachedManifest(
            releaseId: 'rel-disk-1',
            etag: '"m-disk"',
            rawJson: _manifestJson('rel-disk-1', ['home']),
            updatedAtMs: 10,
          ),
        );
        await cache1.putScreen(
          CachedScreen(
            screenId: 'home',
            releaseId: 'rel-disk-1',
            etag: '"s-disk"',
            rawJson: homeJson,
            byteSize: utf8.encode(homeJson).length,
            updatedAtMs: 10,
            lastAccessedAtMs: 10,
          ),
        );
        final filePath = await cache1.debugScreenFilePath('home');
        expect(filePath, isNotNull);
        expect(File(filePath!).existsSync(), isTrue);
        await cache1.close();

        // Reopen with a fresh SqlitePulseCache instance.
        final cache2 = SqlitePulseCache(
          dbPath: dbPath,
          cacheDir: filesDir,
          databaseFactoryOverride: databaseFactoryFfi,
        );
        await cache2.init();
        expect((await cache2.getManifest())?.releaseId, equals('rel-disk-1'));
        expect((await cache2.getScreen('home'))?.rawJson, equals(homeJson));

        // Simulate corrupted stored file on disk -> safely returns null and cleans up.
        await File(filePath).writeAsString('corrupted-payload-bytes');
        expect(await cache2.getScreen('home'), isNull);
        expect(File(filePath).existsSync(), isFalse);

        // Store another screen, delete its file manually -> safely returns null.
        await cache2.putScreen(
          CachedScreen(
            screenId: 'about',
            releaseId: 'rel-disk-1',
            etag: '"s-about"',
            rawJson: _screenJson('about', 'About'),
            byteSize: 50,
            updatedAtMs: 20,
            lastAccessedAtMs: 20,
          ),
        );
        final aboutPath = await cache2.debugScreenFilePath('about');
        await File(aboutPath!).delete();
        expect(await cache2.getScreen('about'), isNull);

        // Put a valid screen again and verify clear() removes both SQLite rows and files.
        await cache2.putScreen(
          CachedScreen(
            screenId: 'home',
            releaseId: 'rel-disk-1',
            etag: '"s-disk"',
            rawJson: homeJson,
            byteSize: utf8.encode(homeJson).length,
            updatedAtMs: 30,
            lastAccessedAtMs: 30,
          ),
        );
        final homePath2 = await cache2.debugScreenFilePath('home');
        expect(File(homePath2!).existsSync(), isTrue);
        await cache2.clear();
        expect(await cache2.getManifest(), isNull);
        expect(await cache2.getScreen('home'), isNull);
        expect(File(homePath2).existsSync(), isFalse);

        await cache2.close();
      },
    );
  });

  group('PulseHttpClient (SDK-12)', () {
    test('sends X-Pulse-Key, X-Pulse-SDK-Version, and If-None-Match', () async {
      late Map<String, String> capturedHeaders;
      final client = MockClient((req) async {
        capturedHeaders = req.headers;
        return http.Response(
          _manifestJson('rel-1', ['home']),
          200,
          headers: {'etag': '"m-etag"'},
        );
      });

      final pulseHttp = PulseHttpClient(
        baseUrl: 'https://api.pulse.test',
        sdkKey: 'pk_test_123',
        sdkVersion: '1.2.0',
        client: client,
      );

      final res = await pulseHttp.fetchManifest(etag: '"old-etag"');
      expect(res, isA<ManifestFetched>());
      expect(capturedHeaders['X-Pulse-Key'], equals('pk_test_123'));
      expect(capturedHeaders['X-Pulse-SDK-Version'], equals('1.2.0'));
      expect(capturedHeaders['If-None-Match'], equals('"old-etag"'));
    });
  });

  group('Sync initialization ordering and idempotency (Fix 1)', () {
    test(
      'blocks screen fetching until delayed cache init, hydration, and manifest sync complete',
      () async {
        final cacheInitCompleter = Completer<void>();
        final manifestCompleter = Completer<void>();
        final events = <String>[];

        var getManifestCalls = 0;
        final cache = _ControllableCache(
          initFuture: () async {
            events.add('cache_init_start');
            await cacheInitCompleter.future;
            events.add('cache_init_done');
          },
          getManifestFuture: () async {
            getManifestCalls++;
            events.add(
              getManifestCalls == 1 ? 'manifest_hydrate' : 'manifest_etag_read',
            );
            return CachedManifest(
              releaseId: 'rel-cached',
              etag: '"m-cached"',
              rawJson: _manifestJson('rel-cached', ['home']),
              updatedAtMs: 1,
            );
          },
        );

        final client = MockClient((req) async {
          if (req.url.path == '/v1/sdk/manifest') {
            events.add('manifest_fetch_start');
            await manifestCompleter.future;
            events.add('manifest_fetch_done');
            return http.Response(
              _manifestJson('rel-net-2', ['home']),
              200,
              headers: {'etag': '"m-net-2"'},
            );
          }
          if (req.url.path == '/v1/sdk/screens/home') {
            events.add('screen_fetch');
            return http.Response(
              _screenJson('home', 'Network Screen 2'),
              200,
              headers: {'etag': '"s-2"'},
            );
          }
          return http.Response('Not found', 404);
        });

        final httpClient = PulseHttpClient(
          baseUrl: 'https://api.pulse.test',
          sdkKey: 'pk_test',
          sdkVersion: '1.0.0',
          client: client,
        );

        final manager = PulseSyncManager(
          cache: cache,
          bannerStore: BannerDismissStore(),
          httpClient: httpClient,
          updateInterval: Duration.zero,
        );
        addTearDown(manager.dispose);

        // Concurrent start() callers share the exact same initialization Future.
        final start1 = manager.start();
        final start2 = manager.start();
        expect(identical(start1, start2), isTrue);

        // Screen load requested while init + manifest sync are still pending.
        var screenCompleted = false;
        final screenFuture = manager.loadScreen('home').then((val) {
          screenCompleted = true;
          return val;
        });

        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(events, equals(['cache_init_start']));
        expect(screenCompleted, isFalse);

        // Release cache.init() -> hydration must finish before manifest network sync.
        cacheInitCompleter.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(manager.activeReleaseId, equals('rel-cached'));
        expect(
          events,
          containsAllInOrder([
            'cache_init_start',
            'cache_init_done',
            'manifest_hydrate',
            'manifest_etag_read',
            'manifest_fetch_start',
          ]),
        );
        expect(events.contains('screen_fetch'), isFalse);
        expect(screenCompleted, isFalse);

        // Release manifest fetch -> only now can screen fetching proceed.
        manifestCompleter.complete();
        await Future.wait([start1, start2]);
        final raw = await screenFuture;

        expect(screenCompleted, isTrue);
        expect(raw, contains('Network Screen 2'));
        expect(cache.initCalls, equals(1));
        expect(
          events,
          equals([
            'cache_init_start',
            'cache_init_done',
            'manifest_hydrate',
            'manifest_etag_read',
            'manifest_fetch_start',
            'manifest_fetch_done',
            'screen_fetch',
          ]),
        );
      },
    );

    test(
      'allows retry after failed initialization without duplicating timers or observers',
      () async {
        final cache = _ControllableCache(failInitCount: 1);
        final client = MockClient((req) async {
          if (req.url.path == '/v1/sdk/manifest') {
            return http.Response(_manifestJson('rel-1', ['home']), 200);
          }
          return http.Response('Not found', 404);
        });

        final manager = PulseSyncManager(
          cache: cache,
          bannerStore: BannerDismissStore(),
          httpClient: PulseHttpClient(
            baseUrl: 'https://api.pulse.test',
            sdkKey: 'pk_test',
            sdkVersion: '1.0.0',
            client: client,
          ),
          updateInterval: Duration.zero,
        );
        addTearDown(manager.dispose);

        await expectLater(manager.start(), throwsStateError);
        // Subsequent retry succeeds cleanly.
        await manager.start();
        expect(manager.activeReleaseId, equals('rel-1'));
        expect(cache.initCalls, equals(2));

        // Idempotent subsequent calls do not re-run init.
        await manager.start();
        expect(cache.initCalls, equals(2));
      },
    );
  });

  group('Manifest validation (Fix 5)', () {
    test(
      'rejects malformed manifests and preserves last-known-good manifest & theme',
      () async {
        var manifestBody = _manifestJson(
          'rel-good',
          ['home'],
          tokenSet: {
            'colors': {'color.primary': '#112233'},
            'typography': {
              'text.body': {'fontSize': 16},
            },
            'spacing': {'space.md': 12},
          },
        );
        var manifestEtag = '"m-good"';

        final client = MockClient((req) async {
          if (req.url.path == '/v1/sdk/manifest') {
            return http.Response(
              manifestBody,
              200,
              headers: {'etag': manifestEtag},
            );
          }
          return http.Response('Not found', 404);
        });

        final cache = MemoryPulseCache();
        final diagnostics = <PulseDiagnostic>[];
        final appliedThemes = <PulseTheme>[];

        final manager = PulseSyncManager(
          cache: cache,
          bannerStore: BannerDismissStore(),
          httpClient: PulseHttpClient(
            baseUrl: 'https://api.pulse.test',
            sdkKey: 'pk_test',
            sdkVersion: '1.0.0',
            client: client,
          ),
          updateInterval: Duration.zero,
          onDiagnostic: diagnostics.add,
          onThemeUpdated: appliedThemes.add,
        );
        addTearDown(manager.dispose);

        await manager.start();
        expect(manager.activeReleaseId, equals('rel-good'));
        expect(appliedThemes.length, equals(1));

        final invalidManifests = <String>[
          // Missing releaseId
          jsonEncode({
            'screens': [
              {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
            ],
          }),
          // Blank / whitespace releaseId
          jsonEncode({
            'releaseId': 'bad release',
            'screens': [
              {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
            ],
          }),
          // Missing screens array
          jsonEncode({'releaseId': 'rel-bad-screens'}),
          // Invalid screenId slug
          jsonEncode({
            'releaseId': 'rel-bad-slug',
            'screens': [
              {'screenId': 'Home_Invalid', 'version': 1, 'minSdk': '1.0.0'},
            ],
          }),
          // Duplicate screenId
          jsonEncode({
            'releaseId': 'rel-dup',
            'screens': [
              {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
              {'screenId': 'home', 'version': 2, 'minSdk': '1.0.0'},
            ],
          }),
          // Invalid tokenSet (bad color hex)
          jsonEncode({
            'releaseId': 'rel-bad-tokens',
            'tokenSetVersion': 2,
            'tokenSet': {
              'colors': {'color.primary': 'not-a-hex'},
              'typography': {
                'text.body': {'fontSize': 16},
              },
              'spacing': {'space.md': 12},
            },
            'screens': [
              {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
            ],
          }),
        ];

        for (var i = 0; i < invalidManifests.length; i++) {
          diagnostics.clear();
          manifestBody = invalidManifests[i];
          manifestEtag = '"m-bad-$i"';
          await manager.syncNow();

          expect(manager.activeReleaseId, equals('rel-good'));
          expect((await cache.getManifest())?.releaseId, equals('rel-good'));
          expect(appliedThemes.length, equals(1));
          expect(
            diagnostics.any((d) => d.code == 'INVALID_MANIFEST'),
            isTrue,
            reason: 'Expected INVALID_MANIFEST diagnostic for case $i',
          );
        }
      },
    );
  });

  group('Sync, Last-Known-Good, Rollback & Offline (SDK-3 to SDK-8)', () {
    testWidgets(
      'keeps last-known-good on invalid update and 426, and follows rollback by releaseId',
      (tester) async {
        var activeRelease = 'rel-2';
        var homeContent = _screenJson('home', 'Release 2 Home');
        var screenStatusCode = 200;
        var offline = false;

        final client = MockClient((req) async {
          if (offline) {
            throw const SocketException('Offline');
          }
          if (req.url.path == '/v1/sdk/manifest') {
            return http.Response(
              _manifestJson(activeRelease, ['home']),
              200,
              headers: {'etag': '"$activeRelease"'},
            );
          }
          if (req.url.path == '/v1/sdk/screens/home') {
            if (screenStatusCode == 426) {
              return http.Response(
                jsonEncode({
                  'code': 'UPDATE_REQUIRED',
                  'screenId': 'home',
                  'minSdk': '2.0.0',
                  'clientSdk': '1.0.0',
                  'message': 'Update required',
                }),
                426,
              );
            }
            return http.Response(
              homeContent,
              200,
              headers: {'etag': '"$activeRelease-home"'},
            );
          }
          return http.Response('Not found', 404);
        });

        final cache = MemoryPulseCache();
        final diagnostics = <PulseDiagnostic>[];

        Pulse.init(
          PulseConfig(
            sdkKey: 'pk_test',
            baseUrl: 'https://api.pulse.test',
            prefetchScreenIds: const ['home'],
            updateInterval: Duration.zero,
            cache: cache,
            httpClient: client,
            onDiagnostic: diagnostics.add,
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'home')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Release 2 Home'), findsOneWidget);

        // 1. Invalid download from server keeps last-known-good (SDK-4)
        activeRelease = 'rel-3-bad';
        homeContent = '{"schemaVersion": 999}';
        await Pulse.instance.syncManager.syncNow();
        await tester.pumpAndSettle();
        expect(find.text('Release 2 Home'), findsOneWidget);

        // 2. 426 UPDATE_REQUIRED keeps last-known-good and reports diagnostic
        activeRelease = 'rel-4-future';
        screenStatusCode = 426;
        await Pulse.instance.syncManager.syncNow();
        await tester.pumpAndSettle();
        expect(find.text('Release 2 Home'), findsOneWidget);
        expect(diagnostics.any((d) => d.code == 'UPDATE_REQUIRED'), isTrue);

        // 3. Rollback to rel-1 (releaseId change, never comparing versions) (SDK-5)
        screenStatusCode = 200;
        activeRelease = 'rel-1';
        homeContent = _screenJson('home', 'Release 1 Rollback');
        await Pulse.instance.syncManager.syncNow();
        await tester.pumpAndSettle();
        expect(find.text('Release 1 Rollback'), findsOneWidget);

        // 4. Offline still renders cached Release 1 (SDK-8)
        offline = true;
        await Pulse.instance.syncManager.syncNow();
        await tester.pumpAndSettle();
        expect(find.text('Release 1 Rollback'), findsOneWidget);
      },
    );

    test('triggers sync on foreground resume (SDK-3)', () async {
      var manifestCalls = 0;
      final client = MockClient((req) async {
        if (req.url.path == '/v1/sdk/manifest') {
          manifestCalls++;
          return http.Response(_manifestJson('rel-1', const []), 200);
        }
        return http.Response('Not found', 404);
      });

      final sdk = Pulse.init(
        PulseConfig(
          sdkKey: 'pk_test',
          baseUrl: 'https://api.pulse.test',
          updateInterval: Duration.zero,
          cache: MemoryPulseCache(),
          httpClient: client,
        ),
      );
      await sdk.syncManager.start();
      final beforeResume = manifestCalls;

      sdk.syncManager.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(manifestCalls, greaterThan(beforeResume));
    });
  });
}
