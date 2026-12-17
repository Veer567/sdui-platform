import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

/// Integration tests verifying older SDK compatibility (B-9, C-11, SDK-6, SDK-12).
void main() {
  tearDown(Pulse.reset);

  group('Older SDK compatibility & fallback (Fix 7)', () {
    testWidgets(
      'older SDK handles compatibility response, renders fallback, blocks unsupported action, and reports diagnostics',
      (tester) async {
        final capturedSdkVersions = <String?>[];
        var futureHostActionCalled = false;
        var legacyHostActionCalled = false;
        final diagnostics = <PulseDiagnostic>[];

        final client = MockClient((req) async {
          capturedSdkVersions.add(req.headers['X-Pulse-SDK-Version']);
          if (req.url.path == '/v1/sdk/manifest') {
            return http.Response(
              jsonEncode({
                'releaseId': 'rel-compat-1',
                'tokenSetVersion': 1,
                'screens': [
                  {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
                ],
              }),
              200,
              headers: {'etag': '"m-compat-1"'},
            );
          }
          if (req.url.path == '/v1/sdk/screens/home') {
            return http.Response(
              jsonEncode({
                'schemaVersion': 1,
                'screenId': 'home',
                'root': {
                  'id': 'root-col',
                  'type': 'column',
                  'children': [
                    {
                      'id': 'future-feature',
                      'type': 'button',
                      'minSdk': '2.0.0',
                      'props': {'label': 'Future 2.0 Feature'},
                      'action': {
                        'type': 'host_action',
                        'name': 'future_only_action',
                      },
                      'fallback': {
                        'id': 'legacy-fallback-btn',
                        'type': 'button',
                        'props': {'label': 'Use Legacy Feature'},
                        'action': {
                          'type': 'host_action',
                          'name': 'legacy_action',
                        },
                      },
                    },
                    {
                      'id': 'unknown-widget',
                      'type': 'countdown',
                      'props': {'target': '2027-01-01'},
                      'action': {
                        'type': 'host_action',
                        'name': 'future_only_action',
                      },
                      'fallback': {
                        'id': 'countdown-fallback',
                        'type': 'text',
                        'props': {'value': 'Countdown coming soon'},
                      },
                    },
                  ],
                },
              }),
              200,
              headers: {'etag': '"s-compat-1"'},
            );
          }
          return http.Response('Not found', 404);
        });

        Pulse.init(
          PulseConfig(
            sdkKey: 'pk_compat_test',
            baseUrl: 'https://api.pulse.test',
            contractSdkVersion: '1.0.0',
            updateInterval: Duration.zero,
            cache: MemoryPulseCache(),
            httpClient: client,
            hostActions: {
              'future_only_action': (_) {
                futureHostActionCalled = true;
              },
              'legacy_action': (_) {
                legacyHostActionCalled = true;
              },
            },
            onDiagnostic: diagnostics.add,
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: PulseScreen(screenId: 'home')),
          ),
        );
        await tester.pumpAndSettle();

        // Sent X-Pulse-SDK-Version: 1.0.0 on manifest and screen requests.
        expect(capturedSdkVersions, isNotEmpty);
        expect(capturedSdkVersions.every((v) => v == '1.0.0'), isTrue);

        // Unsupported components do not render; valid fallbacks do.
        expect(find.text('Future 2.0 Feature'), findsNothing);
        expect(find.text('Use Legacy Feature'), findsOneWidget);
        expect(find.text('Countdown coming soon'), findsOneWidget);

        // Unsupported functionality did not execute; fallback action works.
        expect(futureHostActionCalled, isFalse);
        await tester.tap(find.text('Use Legacy Feature'));
        await tester.pumpAndSettle();
        expect(legacyHostActionCalled, isTrue);
        expect(futureHostActionCalled, isFalse);

        // Diagnostics were reported for unsupported & unknown components.
        expect(
          diagnostics.any((d) => d.code == 'UNSUPPORTED_COMPONENT'),
          isTrue,
        );
        expect(
          diagnostics.any(
            (d) =>
                d.code == 'UNKNOWN_COMPONENT_TYPE' &&
                d.componentId == 'unknown-widget',
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'handles backend 426 UPDATE_REQUIRED compatibility response safely',
      (tester) async {
        final diagnostics = <PulseDiagnostic>[];

        final client = MockClient((req) async {
          if (req.url.path == '/v1/sdk/manifest') {
            return http.Response(
              jsonEncode({
                'releaseId': 'rel-future',
                'tokenSetVersion': 1,
                'screens': [
                  {'screenId': 'home', 'version': 1, 'minSdk': '2.0.0'},
                ],
              }),
              200,
            );
          }
          if (req.url.path == '/v1/sdk/screens/home') {
            return http.Response(
              jsonEncode({
                'code': 'UPDATE_REQUIRED',
                'screenId': 'home',
                'minSdk': '2.0.0',
                'clientSdk': '1.0.0',
                'message': 'Screen "home" requires SDK >= 2.0.0.',
              }),
              426,
            );
          }
          return http.Response('Not found', 404);
        });

        Pulse.init(
          PulseConfig(
            sdkKey: 'pk_compat_test',
            baseUrl: 'https://api.pulse.test',
            contractSdkVersion: '1.0.0',
            updateInterval: Duration.zero,
            cache: MemoryPulseCache(),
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

        expect(find.text('Unable to display screen "home".'), findsOneWidget);
        expect(diagnostics.any((d) => d.code == 'UPDATE_REQUIRED'), isTrue);
      },
    );
  });
}
