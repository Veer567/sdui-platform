import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

PulseTheme _loadTheme(String name) {
  final raw = File(
    '../../contract/fixtures/tokens/$name.json',
  ).readAsStringSync();
  return PulseTheme.fromTokenSet(
    TokenSet.fromJson(jsonDecode(raw) as Map<String, dynamic>),
  );
}

void main() {
  tearDown(Pulse.reset);

  final lightTheme = _loadTheme('light');
  final darkTheme = _loadTheme('dark');

  final componentFixtures = <String, Map<String, dynamic>>{
    'text': {
      'id': 'g-text',
      'type': 'text',
      'props': {
        'value': 'Tech Fest 2027',
        'style': 'text.heading',
        'color': 'color.primary',
      },
    },
    'image': {
      'id': 'g-image',
      'type': 'image',
      'props': {
        'url': 'https://cdn.example.edu/hero.webp',
        'alt': 'Hero image',
        'width': 160,
        'height': 90,
        'borderRadius': 8,
      },
    },
    'button': {
      'id': 'g-button',
      'type': 'button',
      'props': {'label': 'Register Now', 'variant': 'primary'},
    },
    'card': {
      'id': 'g-card',
      'type': 'card',
      'props': {
        'padding': 'space.md',
        'backgroundColor': 'color.surface',
        'elevation': 2,
      },
      'children': [
        {
          'id': 'g-card-text',
          'type': 'text',
          'props': {'value': 'Inside Card', 'style': 'text.title'},
        },
      ],
    },
    'column': {
      'id': 'g-col',
      'type': 'column',
      'props': {'spacing': 'space.sm', 'padding': 'space.sm'},
      'children': [
        {
          'id': 'g-col-1',
          'type': 'text',
          'props': {'value': 'Row 1'},
        },
        {
          'id': 'g-col-2',
          'type': 'text',
          'props': {'value': 'Row 2'},
        },
      ],
    },
    'row': {
      'id': 'g-row',
      'type': 'row',
      'props': {'spacing': 'space.md', 'mainAlign': 'spaceBetween'},
      'children': [
        {
          'id': 'g-row-1',
          'type': 'text',
          'props': {'value': 'Left'},
        },
        {
          'id': 'g-row-2',
          'type': 'text',
          'props': {'value': 'Right'},
        },
      ],
    },
    'container': {
      'id': 'g-container',
      'type': 'container',
      'props': {
        'padding': 'space.md',
        'backgroundColor': 'color.info',
        'borderColor': 'color.border',
        'borderRadius': 8,
      },
      'children': [
        {
          'id': 'g-container-text',
          'type': 'text',
          'props': {'value': 'Boxed Content'},
        },
      ],
    },
    'list': {
      'id': 'g-list',
      'type': 'list',
      'props': {
        'items': [
          {'title': 'Item A'},
          {'title': 'Item B'},
        ],
        'spacing': 'space.xs',
      },
      'itemTemplate': {
        'id': 'g-list-item',
        'type': 'text',
        'props': {'value': '{{item.title}}'},
      },
    },
    'divider': {
      'id': 'g-divider',
      'type': 'divider',
      'props': {'color': 'color.border', 'thickness': 2, 'spacing': 'space.sm'},
    },
    'banner': {
      'id': 'g-banner',
      'type': 'banner',
      'props': {
        'title': 'Announcement',
        'message': 'Registration is open.',
        'variant': 'info',
        'dismissible': true,
      },
    },
  };

  for (final entry in componentFixtures.entries) {
    for (final themeEntry in {'light': lightTheme, 'dark': darkTheme}.entries) {
      final compName = entry.key;
      final themeName = themeEntry.key;
      final theme = themeEntry.value;

      testWidgets('golden: $compName ($themeName)', (tester) async {
        Pulse.init(PulseConfig(sdkKey: 'golden', theme: theme));
        final screenJson = jsonEncode({
          'schemaVersion': 1,
          'screenId': 'golden-$compName',
          'root': entry.value,
        });

        await tester.binding.setSurfaceSize(const Size(360, 240));
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: PulseScreen(
                screenId: 'golden-$compName',
                rawJson: screenJson,
                theme: theme,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/${compName}_$themeName.png'),
        );
      });
    }
  }
}
