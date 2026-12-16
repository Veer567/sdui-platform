import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide DismissAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

void main() {
  tearDown(Pulse.reset);

  group('PulseTheme', () {
    test('parses light and dark fixture token sets', () {
      final lightJson =
          jsonDecode(
                File(
                  '../../contract/fixtures/tokens/light.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final darkJson =
          jsonDecode(
                File(
                  '../../contract/fixtures/tokens/dark.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;

      final lightTheme = PulseTheme.fromTokenSet(TokenSet.fromJson(lightJson));
      final darkTheme = PulseTheme.fromTokenSet(TokenSet.fromJson(darkJson));

      expect(
        lightTheme.resolveColor('color.primary'),
        equals(const Color(0xFF1A73E8)),
      );
      expect(
        darkTheme.resolveColor('color.primary'),
        equals(const Color(0xFF8AB4F8)),
      );
      expect(lightTheme.resolveSpacing('space.md'), equals(16.0));
      expect(
        lightTheme.resolveTextStyle('text.heading').fontSize,
        equals(24.0),
      );
    });
  });

  group('LocalizedText resolution (C-8)', () {
    test('returns plain strings directly without diagnostics', () {
      final diagnostics = <PulseDiagnostic>[];
      final out = resolveLocalizedText(
        'Hello',
        locale: const Locale('en', 'US'),
        onDiagnostic: diagnostics.add,
      );
      expect(out, equals('Hello'));
      expect(diagnostics, isEmpty);
    });

    test('resolves exact locale, then language, then first entry', () {
      final diagnostics = <PulseDiagnostic>[];
      final map = {'fr': 'Bonjour', 'en-US': 'Howdy', 'en': 'Hello'};

      expect(
        resolveLocalizedText(
          map,
          locale: const Locale('en', 'US'),
          onDiagnostic: diagnostics.add,
        ),
        equals('Howdy'),
      );
      expect(
        resolveLocalizedText(
          map,
          locale: const Locale('en', 'GB'),
          onDiagnostic: diagnostics.add,
        ),
        equals('Hello'),
      );
      expect(
        resolveLocalizedText(
          map,
          locale: const Locale('de'),
          onDiagnostic: diagnostics.add,
        ),
        equals('Bonjour'),
      );
      expect(diagnostics.length, equals(3));
      expect(
        diagnostics.every((d) => d.code == 'LOCALIZED_TEXT_MAP_M1'),
        isTrue,
      );
    });
  });

  group('Bindings (C-5)', () {
    test('resolves plain {{item.field}} lookups and leaves no logic', () {
      expect(
        resolveItemBindings('Event: {{item.title}} ({{item.seats}})', {
          'title': 'Keynote',
          'seats': 100,
        }),
        equals('Event: Keynote (100)'),
      );
      expect(resolveItemBindings('{{item.missing}}', {'a': 1}), equals(''));
    });
  });

  group('ActionDispatcher (SDK-2, SDK-10)', () {
    test(
      'dispatches navigate, external_url, host_action, and dismiss',
      () async {
        final diagnostics = <PulseDiagnostic>[];
        final store = BannerDismissStore();
        String? navScreen;
        Map<String, Object>? navParams;
        Uri? launchedUrl;
        String? hostActionParam;

        final dispatcher = PulseActionDispatcher(
          bannerStore: store,
          onNavigate: (s, p) {
            navScreen = s;
            navParams = p;
          },
          onExternalUrl: (u) {
            launchedUrl = u;
          },
          hostActions: {
            'register': (p) {
              hostActionParam = p?['eventId'] as String?;
            },
          },
          onDiagnostic: diagnostics.add,
        );

        await dispatcher.dispatch(
          const NavigateAction(screenId: 'detail', params: {'id': '1'}),
          componentId: 'btn1',
          screenId: 'home',
        );
        expect(navScreen, equals('detail'));
        expect(navParams, equals({'id': '1'}));

        await dispatcher.dispatch(
          const ExternalUrlAction(url: 'https://example.com'),
          componentId: 'btn2',
          screenId: 'home',
        );
        expect(launchedUrl, equals(Uri.parse('https://example.com')));

        await dispatcher.dispatch(
          const ExternalUrlAction(url: 'javascript:alert(1)'),
          componentId: 'btn3',
          screenId: 'home',
        );
        expect(
          diagnostics.any((d) => d.code == 'DISALLOWED_URL_SCHEME'),
          isTrue,
        );

        await dispatcher.dispatch(
          const HostAction(name: 'register', params: {'eventId': 'evt-9'}),
          componentId: 'btn4',
          screenId: 'home',
        );
        expect(hostActionParam, equals('evt-9'));

        await dispatcher.dispatch(
          const DismissAction(),
          componentId: 'banner-1',
          screenId: 'home',
        );
        expect(store.isDismissed('banner-1'), isTrue);
      },
    );
  });

  group('Fallback & Compatibility (SDK-6, C-11)', () {
    testWidgets('renders fallback when minSdk exceeds SDK version', (
      tester,
    ) async {
      final diagnostics = <PulseDiagnostic>[];
      Pulse.init(
        PulseConfig(
          sdkKey: 'test',
          contractSdkVersion: '1.0.0',
          onDiagnostic: diagnostics.add,
        ),
      );

      final json = jsonEncode({
        'schemaVersion': 1,
        'screenId': 'compat-test',
        'root': {
          'id': 'future-btn',
          'type': 'button',
          'minSdk': '1.2.0',
          'props': {'label': 'Future Button'},
          'fallback': {
            'id': 'legacy-text',
            'type': 'text',
            'props': {'value': 'Update app for this feature'},
          },
        },
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PulseScreen(screenId: 'compat-test', rawJson: json),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Future Button'), findsNothing);
      expect(find.text('Update app for this feature'), findsOneWidget);
      expect(diagnostics.any((d) => d.code == 'UNSUPPORTED_COMPONENT'), isTrue);
    });
  });
}
