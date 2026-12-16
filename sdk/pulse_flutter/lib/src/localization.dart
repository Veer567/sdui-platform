import 'package:flutter/widgets.dart';

import 'pulse_config.dart';

/// Resolves a contract localized-text value (`String` or `Map<String, dynamic>`)
/// according to C-8:
/// 1. Plain string -> returned directly.
/// 2. Map -> exact device locale, then device language, then first entry,
///    and reports a diagnostic.
String resolveLocalizedText(
  Object? raw, {
  Locale? locale,
  PulseDiagnosticCallback? onDiagnostic,
  String? componentId,
  String? screenId,
}) {
  if (raw == null) return '';
  if (raw is String) return raw;
  if (raw is Map) {
    onDiagnostic?.call(
      PulseDiagnostic(
        code: 'LOCALIZED_TEXT_MAP_M1',
        message:
            'Received M2 locale map in M1 SDK; resolving by device locale.',
        severity: DiagnosticSeverity.info,
        componentId: componentId,
        screenId: screenId,
      ),
    );

    if (raw.isEmpty) return '';

    final entries = raw.map((k, v) => MapEntry(k.toString(), v.toString()));

    if (locale != null) {
      final fullTag =
          locale.countryCode != null && locale.countryCode!.isNotEmpty
              ? '${locale.languageCode}-${locale.countryCode}'
              : locale.languageCode;

      for (final entry in entries.entries) {
        if (entry.key.toLowerCase() == fullTag.toLowerCase()) {
          return entry.value;
        }
      }
      for (final entry in entries.entries) {
        if (entry.key.toLowerCase() == locale.languageCode.toLowerCase()) {
          return entry.value;
        }
      }
    }

    return entries.values.first;
  }
  return raw.toString();
}
