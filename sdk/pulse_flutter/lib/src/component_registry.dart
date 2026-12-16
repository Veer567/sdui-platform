import 'package:flutter/widgets.dart';
import 'package:pulse_contract/pulse_contract.dart';

import 'action_dispatcher.dart';
import 'banner_store.dart';
import 'bindings.dart';
import 'components/banner_widget.dart';
import 'components/button_widget.dart';
import 'components/card_widget.dart';
import 'components/column_widget.dart';
import 'components/container_widget.dart';
import 'components/divider_widget.dart';
import 'components/image_widget.dart';
import 'components/list_widget.dart';
import 'components/row_widget.dart';
import 'components/text_widget.dart';
import 'localization.dart';
import 'pulse_config.dart';
import 'pulse_theme.dart';

class PulseRenderContext {
  const PulseRenderContext({
    required this.screenId,
    required this.theme,
    required this.contractSdkVersion,
    required this.bannerStore,
    required this.actionDispatcher,
    required this.registry,
    required this.getDataProvider,
    this.onDiagnostic,
    this.itemData,
  });

  final String screenId;
  final PulseTheme theme;
  final String contractSdkVersion;
  final BannerDismissStore bannerStore;
  final PulseActionDispatcher actionDispatcher;
  final ComponentRegistry registry;
  final PulseDataProvider? Function(String name) getDataProvider;
  final PulseDiagnosticCallback? onDiagnostic;
  final Map<String, dynamic>? itemData;

  PulseRenderContext withItemData(Map<String, dynamic> item) {
    return PulseRenderContext(
      screenId: screenId,
      theme: theme,
      contractSdkVersion: contractSdkVersion,
      bannerStore: bannerStore,
      actionDispatcher: actionDispatcher,
      registry: registry,
      getDataProvider: getDataProvider,
      onDiagnostic: onDiagnostic,
      itemData: item,
    );
  }

  String resolveText(BuildContext context, Object? raw, {String? componentId}) {
    final locale = Localizations.maybeLocaleOf(context);
    final localized = resolveLocalizedText(
      raw,
      locale: locale,
      onDiagnostic: onDiagnostic,
      componentId: componentId,
      screenId: screenId,
    );
    return resolveItemBindings(localized, itemData);
  }

  Widget buildComponent(BuildContext context, PulseComponent component) {
    return registry.build(context, component, this);
  }
}

typedef PulseComponentBuilder =
    Widget Function(
      BuildContext context,
      PulseComponent component,
      PulseRenderContext renderContext,
    );

/// Maps M1 component types to widget builders and handles SDK-6 / C-11
/// skip-or-fallback behavior for unknown or unsupported components/actions.
class ComponentRegistry {
  ComponentRegistry(Map<String, PulseComponentBuilder> builders)
    : _builders = Map<String, PulseComponentBuilder>.from(builders);

  factory ComponentRegistry.m1() {
    return ComponentRegistry({
      'text': buildPulseText,
      'image': buildPulseImage,
      'button': buildPulseButton,
      'card': buildPulseCard,
      'column': buildPulseColumn,
      'row': buildPulseRow,
      'container': buildPulseContainer,
      'list': buildPulseList,
      'divider': buildPulseDivider,
      'banner': buildPulseBanner,
    });
  }

  final Map<String, PulseComponentBuilder> _builders;

  void register(String type, PulseComponentBuilder builder) {
    _builders[type] = builder;
  }

  Widget build(
    BuildContext context,
    PulseComponent component,
    PulseRenderContext renderContext,
  ) {
    final builder = _builders[component.type];
    final supported = isComponentSupported(
      componentType: component.type,
      sdkVersion: renderContext.contractSdkVersion,
      instanceMinSdk: component.minSdk,
      actionType: component.action?.type,
    );

    if (builder == null || !supported) {
      final reason =
          builder == null
              ? 'Unknown component type "${component.type}"'
              : 'Component "${component.id}" (type "${component.type}", minSdk "${component.minSdk ?? 'registry'}", action "${component.action?.type ?? 'none'}") is unsupported on SDK ${renderContext.contractSdkVersion}';

      renderContext.onDiagnostic?.call(
        PulseDiagnostic(
          code:
              builder == null
                  ? 'UNKNOWN_COMPONENT_TYPE'
                  : 'UNSUPPORTED_COMPONENT',
          message: reason,
          severity: DiagnosticSeverity.warning,
          componentId: component.id,
          screenId: renderContext.screenId,
        ),
      );

      if (component.fallback != null) {
        return build(context, component.fallback!, renderContext);
      }
      return const SizedBox.shrink();
    }

    return builder(context, component, renderContext);
  }
}
