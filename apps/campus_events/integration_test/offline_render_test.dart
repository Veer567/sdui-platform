import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

/// Phase 4 emulator/integration test: render online, then render offline (SPEC §11).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Pulse.reset);

  testWidgets('renders screen from API, then renders offline from cache', (
    tester,
  ) async {
    final sharedCache = MemoryPulseCache();

    // 1. Online session downloads and caches manifest + home screen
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
              'props': {'value': 'Online Campus Events'},
            },
          }),
          200,
          headers: {'etag': '"s-online"'},
        );
      }
      return http.Response('Not found', 404);
    });

    Pulse.init(
      PulseConfig(
        sdkKey: 'pk_dev_campus_events',
        baseUrl: 'https://api.pulse.test',
        prefetchScreenIds: const ['home'],
        updateInterval: Duration.zero,
        cache: sharedCache,
        httpClient: onlineClient,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PulseScreen(screenId: 'home'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Online Campus Events'), findsOneWidget);

    // 2. Restart app offline with the same persisted cache
    Pulse.reset();
    final offlineClient = MockClient((_) async {
      throw const SocketException('Airplane mode');
    });

    Pulse.init(
      PulseConfig(
        sdkKey: 'pk_dev_campus_events',
        baseUrl: 'https://api.pulse.test',
        updateInterval: Duration.zero,
        cache: sharedCache,
        httpClient: offlineClient,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PulseScreen(screenId: 'home'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Online Campus Events'), findsOneWidget);
  });
}
