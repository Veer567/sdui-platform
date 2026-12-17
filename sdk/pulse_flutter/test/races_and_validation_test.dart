import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

String _textScreen(String screenId, String text) => jsonEncode({
  'schemaVersion': 1,
  'screenId': screenId,
  'root': {
    'id': 'root-$screenId',
    'type': 'text',
    'props': {'value': text},
  },
});

String _listScreen({
  String screenId = 'list-screen',
  List<Map<String, dynamic>>? items,
  String? provider,
  String emptyText = 'No items',
}) => jsonEncode({
  'schemaVersion': 1,
  'screenId': screenId,
  'root': {
    'id': 'my-list',
    'type': 'list',
    'props': {
      if (items != null) 'items': items,
      if (provider != null) 'provider': provider,
      'emptyText': emptyText,
    },
    'itemTemplate': {
      'id': 'row-text',
      'type': 'text',
      'props': {'value': '{{item.title}}'},
    },
  },
});

void main() {
  tearDown(Pulse.reset);

  group('PulseScreen race conditions (Fix 2)', () {
    testWidgets(
      'two requests completing in reverse order keep the newer response',
      (tester) async {
        final req1 = Completer<String>();
        final req2 = Completer<String>();
        var callCount = 0;

        Pulse.init(
          PulseConfig(
            sdkKey: 'test',
            screenLoader: (screenId) {
              callCount++;
              return callCount == 1 ? req1.future : req2.future;
            },
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'home')),
          ),
        );
        await tester.pump();
        expect(callCount, equals(1));

        // Trigger a second load by changing screenId to trigger a newer request,
        // then switching back (or changing screenId) - both test request sequencing.
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'home-v2')),
          ),
        );
        await tester.pump();
        expect(callCount, equals(2));

        // Newer request completes first, older completes second (reverse order).
        req2.complete(_textScreen('home-v2', 'Newer Screen'));
        await tester.pumpAndSettle();
        expect(find.text('Newer Screen'), findsOneWidget);

        req1.complete(_textScreen('home', 'Stale Older Screen'));
        await tester.pumpAndSettle();
        expect(find.text('Newer Screen'), findsOneWidget);
        expect(find.text('Stale Older Screen'), findsNothing);
      },
    );

    testWidgets(
      'changing screenId while first request is pending ignores stale first response',
      (tester) async {
        final firstCompleter = Completer<String>();
        final secondCompleter = Completer<String>();

        Pulse.init(
          PulseConfig(
            sdkKey: 'test',
            screenLoader: (screenId) {
              if (screenId == 'screen-a') return firstCompleter.future;
              return secondCompleter.future;
            },
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'screen-a')),
          ),
        );
        await tester.pump();

        // Switch to screen-b while screen-a is still pending.
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'screen-b')),
          ),
        );
        await tester.pump();

        // First request resolves with screen-a -> must be ignored.
        firstCompleter.complete(_textScreen('screen-a', 'Screen A Stale'));
        await tester.pump();
        expect(find.text('Screen A Stale'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // Second request resolves -> screen-b renders.
        secondCompleter.complete(_textScreen('screen-b', 'Screen B Fresh'));
        await tester.pumpAndSettle();
        expect(find.text('Screen B Fresh'), findsOneWidget);
        expect(find.text('Screen A Stale'), findsNothing);
      },
    );

    testWidgets(
      'sync notification arriving while screen load is pending invalidates older load',
      (tester) async {
        var release = 'rel-1';
        var manifestCalls = 0;
        final screenLoad1 = Completer<String>();
        final screenLoad2 = Completer<String>();
        var screenCalls = 0;

        final client = MockClient((req) async {
          if (req.url.path == '/v1/sdk/manifest') {
            manifestCalls++;
            return http.Response(
              jsonEncode({
                'releaseId': release,
                'tokenSetVersion': 1,
                'screens': [
                  {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
                ],
              }),
              200,
              headers: {'etag': '"$release"'},
            );
          }
          if (req.url.path == '/v1/sdk/screens/home') {
            screenCalls++;
            final body = screenCalls == 1
                ? await screenLoad1.future
                : await screenLoad2.future;
            return http.Response(body, 200, headers: {'etag': '"$release"'});
          }
          return http.Response('Not found', 404);
        });

        final sdk = Pulse.init(
          PulseConfig(
            sdkKey: 'test',
            baseUrl: 'https://api.pulse.test',
            updateInterval: Duration.zero,
            cache: MemoryPulseCache(),
            httpClient: client,
          ),
        );
        await sdk.syncManager.start();
        expect(manifestCalls, equals(1));

        // Mount PulseScreen -> starts screenCalls == 1 (pending).
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'home')),
          ),
        );
        await tester.pump();
        expect(screenCalls, equals(1));

        // Sync notification arrives for rel-2 while screenLoad1 is still pending!
        release = 'rel-2';
        await sdk.syncManager.syncNow();
        await tester.pump();
        expect(screenCalls, equals(2));

        // Newer load completes first.
        screenLoad2.complete(_textScreen('home', 'Release 2 Fresh'));
        await tester.pumpAndSettle();
        expect(find.text('Release 2 Fresh'), findsOneWidget);

        // Stale first load completes afterward -> cannot overwrite Release 2 Fresh.
        screenLoad1.complete(_textScreen('home', 'Release 1 Stale'));
        await tester.pumpAndSettle();
        expect(find.text('Release 2 Fresh'), findsOneWidget);
        expect(find.text('Release 1 Stale'), findsNothing);
      },
    );

    testWidgets(
      'disposed widget cannot update state when pending request resolves or fails',
      (tester) async {
        final pending = Completer<String>();
        Pulse.init(
          PulseConfig(sdkKey: 'test', screenLoader: (_) => pending.future),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'home')),
          ),
        );
        await tester.pump();

        // Dispose PulseScreen before pending completes.
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
        );
        await tester.pump();

        pending.complete(_textScreen('home', 'Late Result'));
        await tester.pumpAndSettle();
        expect(find.text('Late Result'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('List widget provider races & sync error handling (Fix 3)', () {
    testWidgets('static items invalidate pending async provider request', (
      tester,
    ) async {
      final pendingAsync = Completer<List<Map<String, dynamic>>>();
      Pulse.init(
        PulseConfig(
          sdkKey: 'test',
          dataProviders: {'slow_provider': (_) => pendingAsync.future},
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PulseScreen(
              screenId: 'list-test',
              rawJson: _listScreen(provider: 'slow_provider'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Update to static items while slow_provider is still pending.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PulseScreen(
              screenId: 'list-test',
              rawJson: _listScreen(
                items: [
                  {'title': 'Static Item 1'},
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Static Item 1'), findsOneWidget);

      // Resolve stale async provider -> must NOT overwrite static items.
      pendingAsync.complete([
        {'title': 'Stale Async Item'},
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Static Item 1'), findsOneWidget);
      expect(find.text('Stale Async Item'), findsNothing);
    });

    testWidgets('missing provider invalidates pending async provider request', (
      tester,
    ) async {
      final pendingAsync = Completer<List<Map<String, dynamic>>>();
      final diagnostics = <PulseDiagnostic>[];

      Pulse.init(
        PulseConfig(
          sdkKey: 'test',
          dataProviders: {'slow_provider': (_) => pendingAsync.future},
          onDiagnostic: diagnostics.add,
        ),
      );

      final ctx = PulseRenderContext(
        screenId: 'list-screen',
        theme: PulseTheme.fallbackLight(),
        contractSdkVersion: '1.0.0',
        bannerStore: Pulse.instance.bannerStore,
        actionDispatcher: Pulse.instance.actionDispatcher,
        registry: Pulse.instance.registry,
        getDataProvider: Pulse.instance.getDataProvider,
        onDiagnostic: diagnostics.add,
      );

      final slowComponent = PulseComponent.fromJson({
        'id': 'my-list',
        'type': 'list',
        'props': {'provider': 'slow_provider', 'emptyText': 'Empty'},
        'itemTemplate': {
          'id': 'row-text',
          'type': 'text',
          'props': {'value': '{{item.title}}'},
        },
      });

      final missingComponent = PulseComponent.fromJson({
        'id': 'my-list',
        'type': 'list',
        'props': {'provider': 'does_not_exist', 'emptyText': 'Empty'},
        'itemTemplate': {
          'id': 'row-text',
          'type': 'text',
          'props': {'value': '{{item.title}}'},
        },
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (c) => ctx.buildComponent(c, slowComponent)),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Switch to missing provider while slow_provider is pending.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => ctx.buildComponent(c, missingComponent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Empty'), findsOneWidget);
      expect(diagnostics.any((d) => d.code == 'MISSING_DATA_PROVIDER'), isTrue);

      // Stale async response arrives -> must NOT overwrite empty state.
      pendingAsync.complete([
        {'title': 'Stale Item'},
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Empty'), findsOneWidget);
      expect(find.text('Stale Item'), findsNothing);
    });

    testWidgets(
      'two async provider requests completing in reverse order keep newer items',
      (tester) async {
        final c1 = Completer<List<Map<String, dynamic>>>();
        final c2 = Completer<List<Map<String, dynamic>>>();
        Pulse.init(
          PulseConfig(
            sdkKey: 'test',
            dataProviders: {
              'provider_1': (_) => c1.future,
              'provider_2': (_) => c2.future,
            },
          ),
        );

        final ctx = PulseRenderContext(
          screenId: 'list-screen',
          theme: PulseTheme.fallbackLight(),
          contractSdkVersion: '1.0.0',
          bannerStore: Pulse.instance.bannerStore,
          actionDispatcher: Pulse.instance.actionDispatcher,
          registry: Pulse.instance.registry,
          getDataProvider: Pulse.instance.getDataProvider,
        );

        PulseComponent makeList(String providerName) =>
            PulseComponent.fromJson({
              'id': 'my-list',
              'type': 'list',
              'props': {'provider': providerName, 'emptyText': 'Empty'},
              'itemTemplate': {
                'id': 'row-text',
                'type': 'text',
                'props': {'value': '{{item.title}}'},
              },
            });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) => ctx.buildComponent(c, makeList('provider_1')),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) => ctx.buildComponent(c, makeList('provider_2')),
              ),
            ),
          ),
        );
        await tester.pump();

        c2.complete([
          {'title': 'Provider 2 Winner'},
        ]);
        await tester.pumpAndSettle();
        expect(find.text('Provider 2 Winner'), findsOneWidget);

        c1.complete([
          {'title': 'Provider 1 Stale'},
        ]);
        await tester.pumpAndSettle();
        expect(find.text('Provider 2 Winner'), findsOneWidget);
        expect(find.text('Provider 1 Stale'), findsNothing);
      },
    );

    testWidgets(
      'synchronous provider exception is caught, reported, and renders empty state',
      (tester) async {
        final diagnostics = <PulseDiagnostic>[];
        Pulse.init(
          PulseConfig(
            sdkKey: 'test',
            dataProviders: {
              'throwing_sync': (_) {
                throw StateError('Boom sync provider');
              },
            },
            onDiagnostic: diagnostics.add,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PulseScreen(
                screenId: 'list-sync-err',
                rawJson: _listScreen(
                  screenId: 'list-sync-err',
                  provider: 'throwing_sync',
                  emptyText: 'Fallback Empty State',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Fallback Empty State'), findsOneWidget);
        expect(
          diagnostics.any(
            (d) =>
                d.code == 'DATA_PROVIDER_ERROR' &&
                d.message.contains('Boom sync provider'),
          ),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
