import 'dart:async';

import 'package:pulse_contract/pulse_contract.dart';

import 'banner_store.dart';
import 'pulse_config.dart';

/// Dispatches M1 actions (`navigate`, `external_url`, `host_action`, `dismiss`).
/// Never pushes Flutter routes (SDK-2).
class PulseActionDispatcher {
  PulseActionDispatcher({
    required this.bannerStore,
    this.onNavigate,
    this.onExternalUrl,
    Map<String, PulseHostActionHandler>? hostActions,
    this.onDiagnostic,
  }) : _hostActions = Map<String, PulseHostActionHandler>.from(
         hostActions ?? const {},
       );

  final BannerDismissStore bannerStore;
  PulseNavigationCallback? onNavigate;
  PulseExternalUrlCallback? onExternalUrl;
  final Map<String, PulseHostActionHandler> _hostActions;
  PulseDiagnosticCallback? onDiagnostic;

  void registerHostAction(String name, PulseHostActionHandler handler) {
    _hostActions[name] = handler;
  }

  Future<void> dispatch(
    PulseAction action, {
    required String componentId,
    required String screenId,
  }) async {
    switch (action) {
      case NavigateAction(:final screenId, :final params):
        if (onNavigate == null) {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: 'MISSING_NAVIGATION_CALLBACK',
              message:
                  'Navigate action to "$screenId" fired with no registered navigation callback.',
              severity: DiagnosticSeverity.warning,
              componentId: componentId,
              screenId: screenId,
            ),
          );
          return;
        }
        onNavigate!(screenId, params);
        return;

      case ExternalUrlAction(:final url):
        final uri = Uri.tryParse(url);
        final scheme = uri?.scheme.toLowerCase();
        if (uri == null ||
            uri.host.isEmpty ||
            (scheme != 'http' && scheme != 'https')) {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: 'DISALLOWED_URL_SCHEME',
              message: 'Blocked external_url "$url": only http/https allowed.',
              severity: DiagnosticSeverity.error,
              componentId: componentId,
              screenId: screenId,
            ),
          );
          return;
        }
        if (onExternalUrl == null) {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: 'MISSING_EXTERNAL_URL_HANDLER',
              message:
                  'External URL "$url" triggered with no registered external URL handler.',
              severity: DiagnosticSeverity.warning,
              componentId: componentId,
              screenId: screenId,
            ),
          );
          return;
        }
        await onExternalUrl!(uri);
        return;

      case HostAction(:final name, :final params):
        final handler = _hostActions[name];
        if (handler == null) {
          onDiagnostic?.call(
            PulseDiagnostic(
              code: 'UNREGISTERED_HOST_ACTION',
              message: 'No host action registered for "$name".',
              severity: DiagnosticSeverity.warning,
              componentId: componentId,
              screenId: screenId,
            ),
          );
          return;
        }
        await handler(params);
        return;

      case DismissAction():
        bannerStore.dismiss(componentId);
        return;

      case UnknownAction(:final type):
        onDiagnostic?.call(
          PulseDiagnostic(
            code: 'UNKNOWN_ACTION_TYPE',
            message: 'Ignored unknown action type "$type".',
            severity: DiagnosticSeverity.warning,
            componentId: componentId,
            screenId: screenId,
          ),
        );
        return;
    }
  }
}
