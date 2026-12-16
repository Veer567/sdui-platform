import 'dart:convert';
import 'dart:io';

import 'package:pulse_contract/pulse_contract.dart';
import 'package:test/test.dart';

void main() {
  final fixturesRoot = Directory('../fixtures');
  final validDir = Directory('${fixturesRoot.path}/valid');
  final invalidDir = Directory('${fixturesRoot.path}/invalid');
  final tokensDir = Directory('${fixturesRoot.path}/tokens');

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

  group('Dart Contract Validator (C-1 to C-13)', () {
    test('has at least 15 valid and 15 invalid fixtures', () {
      expect(validFiles.length, greaterThanOrEqualTo(15));
      expect(invalidFiles.length, greaterThanOrEqualTo(15));
    });

    for (final file in validFiles) {
      final name = file.uri.pathSegments.last;
      test('accepts and parses valid fixture: $name', () {
        final raw = file.readAsStringSync();
        final result = validateScreen(raw);
        expect(result.issues.map((e) => e.message).toList(), isEmpty);
        expect(result.valid, isTrue);
        expect(result.hasFatalIssues, isFalse);

        final screen = PulseScreen.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        expect(screen.schemaVersion, equals(1));
        expect(screen.screenId, isNotEmpty);
      });
    }

    for (final file in invalidFiles) {
      final name = file.uri.pathSegments.last;
      test('rejects invalid fixture: $name', () {
        final raw = file.readAsStringSync();
        final result = validateScreen(raw);
        expect(result.valid, isFalse);
        expect(result.issues, isNotEmpty);
      });
    }

    test(
      'classifies unknown component and action types as non-fatal (C-12)',
      () {
        final unknownComp = validateScreen(
          File(
            '${invalidDir.path}/c3-unknown-component-type.json',
          ).readAsStringSync(),
        );
        expect(unknownComp.valid, isFalse);
        expect(unknownComp.hasFatalIssues, isFalse);
        expect(
          unknownComp.issues.first.severity,
          equals(IssueSeverity.nonFatal),
        );
        expect(
          unknownComp.issues.first.componentId,
          equals('future-countdown'),
        );

        final unknownAction = validateScreen(
          File(
            '${invalidDir.path}/c4-unknown-action-type.json',
          ).readAsStringSync(),
        );
        expect(unknownAction.valid, isFalse);
        expect(unknownAction.hasFatalIssues, isFalse);
        expect(
          unknownAction.issues.first.severity,
          equals(IssueSeverity.nonFatal),
        );
        expect(unknownAction.issues.first.componentId, equals('share-btn'));
      },
    );

    test('computes effective minSdk (C-11)', () {
      expect(getEffectiveMinSdk(componentType: 'text'), equals('1.0.0'));
      expect(
        getEffectiveMinSdk(componentType: 'button', instanceMinSdk: '1.2.0'),
        equals('1.2.0'),
      );
      expect(getEffectiveMinSdk(componentType: 'countdown'), isNull);
      expect(
        isComponentSupported(
          componentType: 'button',
          instanceMinSdk: '1.2.0',
          sdkVersion: '1.1.0',
        ),
        isFalse,
      );
      expect(
        isComponentSupported(
          componentType: 'button',
          instanceMinSdk: '1.2.0',
          sdkVersion: '1.2.0',
        ),
        isTrue,
      );
    });

    test('validates light and dark token fixtures', () {
      final light = jsonDecode(
        File('${tokensDir.path}/light.json').readAsStringSync(),
      );
      final dark = jsonDecode(
        File('${tokensDir.path}/dark.json').readAsStringSync(),
      );
      expect(validateTokenSet(light), isEmpty);
      expect(validateTokenSet(dark), isEmpty);
      expect(
        TokenSet.fromJson(light as Map<String, dynamic>).colors,
        isNotEmpty,
      );
    });
  });
}
