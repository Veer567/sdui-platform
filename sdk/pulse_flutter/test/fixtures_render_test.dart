import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

void main() {
  tearDown(Pulse.reset);

  final validDir = Directory('../../contract/fixtures/valid');
  final invalidDir = Directory('../../contract/fixtures/invalid');

  final validFiles =
      validDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  final invalidFiles =
      invalidDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  group('All Phase 1 fixtures render or fail safely (Phase 2 Done-when)', () {
    for (final file in validFiles) {
      final name = file.uri.pathSegments.last;
      testWidgets('valid fixture renders without exceptions: $name', (
        tester,
      ) async {
        Pulse.init(
          PulseConfig(
            sdkKey: 'test-key',
            contractSdkVersion: '1.2.0',
            dataProviders: {
              'todays_events': (_) => [
                {'title': 'Sample Event'},
              ],
              'upcoming_events': (_) => [
                {'name': 'Workshop'},
              ],
            },
          ),
        );

        final raw = file.readAsStringSync();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PulseScreen(screenId: name, rawJson: raw),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    for (final file in invalidFiles) {
      final name = file.uri.pathSegments.last;
      testWidgets('invalid fixture fails safely: $name', (tester) async {
        final diagnostics = <PulseDiagnostic>[];
        Pulse.init(
          PulseConfig(
            sdkKey: 'test-key',
            onDiagnostic: diagnostics.add,
            errorBuilder: (_, __) => const Text('Safe Error State'),
          ),
        );

        final raw = file.readAsStringSync();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PulseScreen(screenId: name, rawJson: raw),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(diagnostics, isNotEmpty);

        if (name == 'c3-unknown-component-type.json') {
          // Non-fatal: renders fallback safely (SDK-6, C-12).
          expect(find.text('Starts March 1, 2027'), findsOneWidget);
        } else if (name == 'c4-unknown-action-type.json') {
          // Non-fatal: unknown action with no fallback is skipped safely.
          expect(find.text('Safe Error State'), findsNothing);
        } else {
          // Fatal: rejected and errorBuilder rendered (C-12).
          expect(find.text('Safe Error State'), findsOneWidget);
        }
      });
    }
  });
}
