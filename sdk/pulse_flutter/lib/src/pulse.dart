import 'dart:async';

import 'package:flutter/widgets.dart';

import 'action_dispatcher.dart';
import 'banner_store.dart';
import 'component_registry.dart';
import 'pulse_config.dart';
import 'pulse_theme.dart';

/// Main Pulse SDK entry point (SDK-1).
class Pulse {
  Pulse._(PulseConfig config)
    : _config = config,
      bannerStore = BannerDismissStore(),
      registry = ComponentRegistry.m1(),
      theme =
          config.theme ??
          (config.tokens != null
              ? PulseTheme.fromTokenSet(config.tokens!)
              : PulseTheme.fallbackLight()),
      _dataProviders = Map<String, PulseDataProvider>.from(
        config.dataProviders,
      ),
      _screenLoader = config.screenLoader {
    actionDispatcher = PulseActionDispatcher(
      bannerStore: bannerStore,
      onNavigate: config.onNavigate,
      onExternalUrl: config.onExternalUrl,
      hostActions: config.hostActions,
      onDiagnostic: config.onDiagnostic,
    );
  }

  static Pulse? _instance;

  static Pulse get instance {
    final current = _instance;
    if (current == null) {
      throw StateError(
        'Pulse has not been initialized. Call Pulse.init(config) first.',
      );
    }
    return current;
  }

  static bool get isInitialized => _instance != null;

  static Pulse init(PulseConfig config) {
    final sdk = Pulse._(config);
    _instance = sdk;
    return sdk;
  }

  /// Visible for testing.
  static void reset() {
    _instance = null;
  }

  final PulseConfig _config;
  final BannerDismissStore bannerStore;
  final ComponentRegistry registry;
  PulseTheme theme;
  late final PulseActionDispatcher actionDispatcher;
  final Map<String, PulseDataProvider> _dataProviders;
  final Map<String, String> _localScreens = <String, String>{};
  PulseScreenLoader? _screenLoader;

  String get sdkKey => _config.sdkKey;
  List<String> get prefetchScreenIds => _config.prefetchScreenIds;
  bool get enableProductAnalytics => _config.enableProductAnalytics;
  bool get enableErrorReporting => _config.enableErrorReporting;
  String get contractSdkVersion => _config.contractSdkVersion;
  PulseDiagnosticCallback? get onDiagnostic => _config.onDiagnostic;
  WidgetBuilder? get loadingBuilder => _config.loadingBuilder;
  PulseErrorBuilder? get errorBuilder => _config.errorBuilder;

  void registerNavigation(PulseNavigationCallback callback) {
    actionDispatcher.onNavigate = callback;
  }

  void registerExternalUrl(PulseExternalUrlCallback callback) {
    actionDispatcher.onExternalUrl = callback;
  }

  void registerHostAction(String name, PulseHostActionHandler handler) {
    actionDispatcher.registerHostAction(name, handler);
  }

  void registerDataProvider(String name, PulseDataProvider provider) {
    _dataProviders[name] = provider;
  }

  PulseDataProvider? getDataProvider(String name) => _dataProviders[name];

  void registerLocalScreen(String screenId, String jsonContent) {
    _localScreens[screenId] = jsonContent;
  }

  void registerScreenLoader(PulseScreenLoader loader) {
    _screenLoader = loader;
  }

  Future<String> loadScreenJson(String screenId) async {
    final inline = _localScreens[screenId];
    if (inline != null) return inline;
    final loader = _screenLoader;
    if (loader != null) {
      return await loader(screenId);
    }
    throw StateError(
      'No local screen or screenLoader registered for screenId "$screenId".',
    );
  }

  void reportDiagnostic(PulseDiagnostic diagnostic) {
    _config.onDiagnostic?.call(diagnostic);
  }
}
