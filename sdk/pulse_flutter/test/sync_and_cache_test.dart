import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

String _manifestJson(String releaseId, List<String> slugs) => jsonEncode({
  'releaseId': releaseId,
  'tokenSetVersion': 1,
  'tokenSet': {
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

void main() {
  sqfliteFfiInit();

  tearDown(Pulse.reset);

  group('SqlitePulseCache (SDK-7, SDK-10, O-07)', () {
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
        expect(await cache.getScreen('s2'), isNotNull);

        await cache.markBannerDismissed('banner-1');
        expect(await cache.getDismissedBanners(), equals({'banner-1'}));

        await cache.close();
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
