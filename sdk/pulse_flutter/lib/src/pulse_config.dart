import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:pulse_contract/pulse_contract.dart';

import 'cache/pulse_cache.dart';
import 'pulse_theme.dart';

enum DiagnosticSeverity { info, warning, error }

class PulseDiagnostic {
  const PulseDiagnostic({
    required this.code,
    required this.message,
    this.severity = DiagnosticSeverity.warning,
    this.componentId,
    this.screenId,
  });

  final String code;
  final String message;
  final DiagnosticSeverity severity;
  final String? componentId;
  final String? screenId;
}

typedef PulseNavigationCallback =
    void Function(String screenId, Map<String, Object>? params);

typedef PulseExternalUrlCallback = FutureOr<void> Function(Uri url);

typedef PulseHostActionHandler =
    FutureOr<void> Function(Map<String, Object>? params);

typedef PulseDataProvider =
    FutureOr<List<Map<String, dynamic>>> Function(String screenId);

typedef PulseDiagnosticCallback = void Function(PulseDiagnostic diagnostic);

typedef PulseErrorBuilder = Widget Function(BuildContext context, Object error);

typedef PulseScreenLoader = FutureOr<String> Function(String screenId);

/// Configuration passed to `Pulse.init(config)` (SDK-1, SDK-11).
class PulseConfig {
  const PulseConfig({
    required this.sdkKey,
    this.baseUrl,
    this.prefetchScreenIds = const [],
    this.updateInterval = const Duration(minutes: 5),
    this.cache,
    this.httpClient,
    this.enableProductAnalytics = true,
    this.enableErrorReporting = true,
    this.contractSdkVersion = '1.0.0',
    this.onNavigate,
    this.onExternalUrl,
    this.hostActions = const {},
    this.dataProviders = const {},
    this.onDiagnostic,
    this.loadingBuilder,
    this.errorBuilder,
    this.screenLoader,
    this.tokens,
    this.theme,
  });

  final String sdkKey;

  /// Backend base URL (e.g. `https://api.pulse.example`). When null, runs in
  /// local-only mode without network sync.
  final String? baseUrl;
  final List<String> prefetchScreenIds;
  final Duration updateInterval;
  final PulseCache? cache;
  final http.Client? httpClient;
  final bool enableProductAnalytics;
  final bool enableErrorReporting;

  /// Contract compatibility semver used for `minSdk` checks (C-11).
  final String contractSdkVersion;

  final PulseNavigationCallback? onNavigate;
  final PulseExternalUrlCallback? onExternalUrl;
  final Map<String, PulseHostActionHandler> hostActions;
  final Map<String, PulseDataProvider> dataProviders;
  final PulseDiagnosticCallback? onDiagnostic;
  final WidgetBuilder? loadingBuilder;
  final PulseErrorBuilder? errorBuilder;
  final PulseScreenLoader? screenLoader;
  final TokenSet? tokens;
  final PulseTheme? theme;
}
