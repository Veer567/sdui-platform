import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseCard(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final paddingVal = renderContext.theme.resolveSpacing(
    props['padding'] as String?,
    fallback: renderContext.theme.resolveSpacing('space.md', fallback: 12),
  );
  final bgColor = renderContext.theme.resolveColor(
    props['backgroundColor'] as String?,
    fallback: renderContext.theme.resolveColor(
      'color.surface',
      fallback: Colors.white,
    ),
  );
  final borderRadius = (props['borderRadius'] as num?)?.toDouble() ?? 12;
  final elevation = (props['elevation'] as num?)?.toDouble() ?? 1;

  final children =
      (component.children ?? const [])
          .map((c) => renderContext.buildComponent(context, c))
          .toList();

  Widget body = Padding(
    padding: EdgeInsets.all(paddingVal),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  if (component.action != null) {
    body = Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap:
            () => renderContext.actionDispatcher.dispatch(
              component.action!,
              componentId: component.id,
              screenId: renderContext.screenId,
            ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: body,
        ),
      ),
    );
  }

  return Card(
    color: bgColor,
    elevation: elevation,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(borderRadius),
    ),
    clipBehavior: Clip.antiAlias,
    child: body,
  );
}
