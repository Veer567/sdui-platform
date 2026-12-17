import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart' hide PulseScreen;
import 'package:pulse_contract/pulse_contract.dart'
    as contract
    show PulseScreen;

import 'component_registry.dart';
import 'pulse.dart';
import 'pulse_config.dart';
import 'pulse_theme.dart';
import 'sync/pulse_sync_manager.dart';

class PulseScreenValidationException implements Exception {
  const PulseScreenValidationException(this.screenId, this.issues);

  final String screenId;
  final List<ValidationIssue> issues;

  @override
  String toString() =>
      'PulseScreenValidationException($screenId): ${issues.map((i) => i.message).join('; ')}';
}

/// Renders a Pulse server-driven screen by `screenId` (SDK-1, SDK-4, SDK-6).
class PulseScreen extends StatefulWidget {
  const PulseScreen({
    super.key,
    required this.screenId,
    this.rawJson,
    this.theme,
    this.loadingBuilder,
    this.errorBuilder,
  });

  final String screenId;

  /// Optional inline JSON string (skips `Pulse.instance.loadScreenJson` when provided).
  final String? rawJson;
  final PulseTheme? theme;
  final WidgetBuilder? loadingBuilder;
  final PulseErrorBuilder? errorBuilder;

  @override
  State<PulseScreen> createState() => _PulseScreenState();
}

class _PulseScreenState extends State<PulseScreen> {
  int _requestGeneration = 0;
  PulseSyncManager? _syncManager;
  Object? _error;
  contract.PulseScreen? _parsedScreen;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _syncManager = Pulse.instance.syncManager;
    _syncManager!.addListener(_onSyncUpdated);
    _load();
  }

  @override
  void dispose() {
    ++_requestGeneration;
    final syncManager = _syncManager;
    if (syncManager != null && !syncManager.isDisposed) {
      syncManager.removeListener(_onSyncUpdated);
    }
    super.dispose();
  }

  void _onSyncUpdated() {
    if (widget.rawJson == null && mounted) {
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant PulseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.screenId != widget.screenId ||
        oldWidget.rawJson != widget.rawJson) {
      _load();
    }
  }

  Future<void> _load() async {
    final requestId = ++_requestGeneration;
    final targetScreenId = widget.screenId;
    final inlineRawJson = widget.rawJson;

    setState(() {
      _loading = true;
      _error = null;
      _parsedScreen = null;
    });

    try {
      final sdk = Pulse.instance;
      final raw = inlineRawJson ?? await sdk.loadScreenJson(targetScreenId);
      if (!mounted || requestId != _requestGeneration) return;

      final validation = validateScreen(raw);

      for (final issue in validation.issues) {
        sdk.reportDiagnostic(
          PulseDiagnostic(
            code: issue.code,
            message: issue.message,
            severity: issue.severity == IssueSeverity.fatal
                ? DiagnosticSeverity.error
                : DiagnosticSeverity.warning,
            componentId: issue.componentId,
            screenId: targetScreenId,
          ),
        );
      }

      if (validation.hasFatalIssues) {
        throw PulseScreenValidationException(
          targetScreenId,
          validation.issues
              .where((i) => i.severity == IssueSeverity.fatal)
              .toList(),
        );
      }

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final parsed = contract.PulseScreen.fromJson(decoded);

      if (!mounted || requestId != _requestGeneration) return;
      setState(() {
        _parsedScreen = parsed;
        _loading = false;
      });
    } catch (err) {
      if (!mounted || requestId != _requestGeneration) return;
      setState(() {
        _error = err;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sdk = Pulse.instance;
    if (_loading) {
      final builder = widget.loadingBuilder ?? sdk.loadingBuilder;
      if (builder != null) return builder(context);
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null || _parsedScreen == null) {
      final err =
          _error ?? StateError('Screen "${widget.screenId}" failed to load.');
      final builder = widget.errorBuilder ?? sdk.errorBuilder;
      if (builder != null) return builder(context, err);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Unable to display screen "${widget.screenId}".',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final theme = widget.theme ?? sdk.theme;
    final renderContext = PulseRenderContext(
      screenId: _parsedScreen!.screenId,
      theme: theme,
      contractSdkVersion: sdk.contractSdkVersion,
      bannerStore: sdk.bannerStore,
      actionDispatcher: sdk.actionDispatcher,
      registry: sdk.registry,
      getDataProvider: sdk.getDataProvider,
      onDiagnostic: sdk.onDiagnostic,
    );

    return Container(
      color: theme.resolveColor(
        'color.background',
        fallback: Colors.transparent,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(theme.resolveSpacing('space.md', fallback: 16)),
        child: renderContext.buildComponent(context, _parsedScreen!.root),
      ),
    );
  }
}
