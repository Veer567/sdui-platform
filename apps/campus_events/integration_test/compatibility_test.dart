import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

/// Phase 4 integration test: older SDK receives unsupported component with
/// valid fallback, renders fallback, blocks unsupported execution, and reports diagnostics.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() async => Pulse.resetAsync());

  testWidgets(
    'older SDK handles compatibility response, renders fallback, and reports diagnostics',
    (tester) async {
      final diagnostics = <PulseDiagnostic>[];
      var unsupportedActionExecuted = false;
      var fallbackActionExecuted = false;
      final sentSdkVersions = <String?>[];

      final client = MockClient((req) async {
        sentSdkVersions.add(req.headers['X-Pulse-SDK-Version']);
        if (req.url.path == '/v1/sdk/manifest') {
          return http.Response(
            jsonEncode({
              'releaseId': 'rel-compat-it',
              'tokenSetVersion': 1,
              'screens': [
                {'screenId': 'home', 'version': 1, 'minSdk': '1.0.0'},
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/v1/sdk/screens/home') {
          return http.Response(
            jsonEncode({
              'schemaVersion': 1,
              'screenId': 'home',
              'root': {
                'id': 'future-btn',
                'type': 'button',
                'minSdk': '2.0.0',
                'props': {'label': 'Unsupported 2.0 Action'},
                'action': {'type': 'host_action', 'name': 'future_action'},
                'fallback': {
                  'id': 'legacy-btn',
                  'type': 'button',
                  'props': {'label': 'Compatible Fallback Action'},
                  'action': {'type': 'host_action', 'name': 'legacy_action'},
                },
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      Pulse.init(
        PulseConfig(
          sdkKey: 'pk_dev_campus_events',
          baseUrl: 'https://api.pulse.test',
          contractSdkVersion: '1.0.0',
          updateInterval: Duration.zero,
          cache: MemoryPulseCache(),
          httpClient: client,
          hostActions: {
            'future_action': (_) {
              unsupportedActionExecuted = true;
            },
            'legacy_action': (_) {
              fallbackActionExecuted = true;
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

      expect(sentSdkVersions, isNotEmpty);
      expect(sentSdkVersions.every((v) => v == '1.0.0'), isTrue);
      expect(find.text('Unsupported 2.0 Action'), findsNothing);
      expect(find.text('Compatible Fallback Action'), findsOneWidget);

      await tester.tap(find.text('Compatible Fallback Action'));
      await tester.pumpAndSettle();

      expect(fallbackActionExecuted, isTrue);
      expect(unsupportedActionExecuted, isFalse);
      expect(diagnostics.any((d) => d.code == 'UNSUPPORTED_COMPONENT'), isTrue);
    },
  );
}
