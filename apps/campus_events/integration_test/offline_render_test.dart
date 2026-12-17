import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

/// Phase 4 emulator/integration test: real SQLite + filesystem persistence
/// across SDK close and reopen, then offline rendering (SPEC §11, SDK-7, SDK-8).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() async => Pulse.resetAsync());

  testWidgets(
    'persists screen to SQLite + filesystem, closes and reopens DB, and renders offline',
    (tester) async {
      final tempDir = await Directory.systemTemp.createTemp(
        'pulse_offline_it_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final dbPath = '${tempDir.path}/pulse_cache.db';
      final cacheDir = '${tempDir.path}/pulse_files';

      // 1. Online session downloads and caches manifest + home screen into SQLite + filesystem.
      final onlineClient = MockClient((req) async {
        if (req.url.path == '/v1/sdk/manifest') {
          return http.Response(
            jsonEncode({
              'releaseId': 'rel-online-1',
              'tokenSetVersion': 1,
              'screens': [
                {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
              ],
            }),
            200,
            headers: {'etag': '"m-online"'},
          );
        }
        if (req.url.path == '/v1/sdk/screens/home') {
          return http.Response(
            jsonEncode({
              'schemaVersion': 1,
              'screenId': 'home',
              'root': {
                'id': 'home-title',
                'type': 'text',
                'props': {'value': 'Last Known Good Campus Events'},
              },
            }),
            200,
            headers: {'etag': '"s-online"'},
          );
        }
        return http.Response('Not found', 404);
      });

      final firstCache = SqlitePulseCache(dbPath: dbPath, cacheDir: cacheDir);
      Pulse.init(
        PulseConfig(
          sdkKey: 'pk_dev_campus_events',
          baseUrl: 'https://api.pulse.test',
          prefetchScreenIds: const ['home'],
          updateInterval: Duration.zero,
          cache: firstCache,
          httpClient: onlineClient,
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: PulseScreen(screenId: 'home')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Last Known Good Campus Events'), findsOneWidget);

      // Verify screen payload file actually exists on disk.
      final cachedFilePath = await firstCache.debugScreenFilePath('home');
      expect(cachedFilePath, isNotNull);
      expect(File(cachedFilePath!).existsSync(), isTrue);

      // 2. Close cache and tear down SDK completely, then recreate SDK with reopened DB and no network.
      await Pulse.resetAsync();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final offlineClient = MockClient((_) async {
        throw const SocketException('Network disabled (airplane mode)');
      });
      final reopenedCache = SqlitePulseCache(
        dbPath: dbPath,
        cacheDir: cacheDir,
      );

      Pulse.init(
        PulseConfig(
          sdkKey: 'pk_dev_campus_events',
          baseUrl: 'https://api.pulse.test',
          updateInterval: Duration.zero,
          cache: reopenedCache,
          httpClient: offlineClient,
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: PulseScreen(screenId: 'home')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Last Known Good Campus Events'), findsOneWidget);
    },
  );
}
