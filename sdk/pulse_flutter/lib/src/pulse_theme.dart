import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

/// Resolves Pulse design tokens (`color.*`, `text.*`, `space.*`) to Flutter values (C-6).
class PulseTheme {
  const PulseTheme({
    required this.colors,
    required this.typography,
    required this.spacing,
  });

  factory PulseTheme.fromTokenSet(TokenSet tokens) {
    final resolvedColors = <String, Color>{
      for (final e in tokens.colors.entries) e.key: _parseHexColor(e.value),
    };
    final resolvedTypography = <String, TextStyle>{
      for (final e in tokens.typography.entries) e.key: _toTextStyle(e.value),
    };
    return PulseTheme(
      colors: resolvedColors,
      typography: resolvedTypography,
      spacing: Map<String, double>.from(tokens.spacing),
    );
  }

  /// Default light fallback theme when no TokenSet is provided.
  factory PulseTheme.fallbackLight() {
    return const PulseTheme(
      colors: {
        'color.primary': Color(0xFF1A73E8),
        'color.onPrimary': Color(0xFFFFFFFF),
        'color.surface': Color(0xFFFFFFFF),
        'color.background': Color(0xFFF8F9FA),
        'color.textPrimary': Color(0xFF202124),
        'color.textSecondary': Color(0xFF5F6368),
        'color.border': Color(0xFFDADCE0),
        'color.error': Color(0xFFD93025),
        'color.info': Color(0xFFE8F0FE),
      },
      typography: {
        'text.heading': TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          height: 32 / 24,
        ),
        'text.title': TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          height: 24 / 18,
        ),
        'text.body': TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 22 / 15,
        ),
        'text.caption': TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          height: 16 / 12,
        ),
      },
      spacing: {
        'space.none': 0,
        'space.xs': 4,
        'space.sm': 8,
        'space.md': 16,
        'space.lg': 24,
        'space.xl': 32,
      },
    );
  }

  final Map<String, Color> colors;
  final Map<String, TextStyle> typography;
  final Map<String, double> spacing;

  Color resolveColor(
    String? token, {
    Color fallback = const Color(0xFF202124),
  }) {
    if (token == null) return fallback;
    return colors[token] ?? fallback;
  }

  TextStyle resolveTextStyle(String? token) {
    if (token == null) {
      return typography['text.body'] ?? const TextStyle(fontSize: 15);
    }
    return typography[token] ??
        typography['text.body'] ??
        const TextStyle(fontSize: 15);
  }

  double resolveSpacing(String? token, {double fallback = 0}) {
    if (token == null) return fallback;
    return spacing[token] ?? fallback;
  }

  static Color _parseHexColor(String hex) {
    final clean = hex.startsWith('#') ? hex.substring(1) : hex;
    if (clean.length == 6) {
      return Color(int.parse('FF$clean', radix: 16));
    }
    if (clean.length == 8) {
      // Contract uses #RRGGBBAA; Flutter Color uses 0xAARRGGBB.
      final rrggbb = clean.substring(0, 6);
      final aa = clean.substring(6, 8);
      return Color(int.parse('$aa$rrggbb', radix: 16));
    }
    return const Color(0xFF202124);
  }

  static TextStyle _toTextStyle(TypographyToken token) {
    return TextStyle(
      fontSize: token.fontSize,
      fontWeight: _parseFontWeight(token.fontWeight),
      height: token.lineHeight != null
          ? token.lineHeight! / token.fontSize
          : null,
      fontFamily: token.fontFamily,
      letterSpacing: token.letterSpacing,
    );
  }

  static FontWeight? _parseFontWeight(String? weight) {
    switch (weight) {
      case '100':
        return FontWeight.w100;
      case '200':
        return FontWeight.w200;
      case '300':
        return FontWeight.w300;
      case '400':
      case 'normal':
        return FontWeight.w400;
      case '500':
        return FontWeight.w500;
      case '600':
        return FontWeight.w600;
      case '700':
      case 'bold':
        return FontWeight.w700;
      case '800':
        return FontWeight.w800;
      case '900':
        return FontWeight.w900;
      default:
        return null;
    }
  }
}
