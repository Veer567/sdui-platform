import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseContainer(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final padding = renderContext.theme.resolveSpacing(
    props['padding'] as String?,
    fallback: 0,
  );
  final margin = renderContext.theme.resolveSpacing(
    props['margin'] as String?,
    fallback: 0,
  );
  final bgToken = props['backgroundColor'] as String?;
  final borderToken = props['borderColor'] as String?;
  final borderRadius = (props['borderRadius'] as num?)?.toDouble() ?? 0;
  final width = (props['width'] as num?)?.toDouble();
  final height = (props['height'] as num?)?.toDouble();

  final children =
      (component.children ?? const [])
          .map((c) => renderContext.buildComponent(context, c))
          .toList();

  Widget? child;
  if (children.length == 1) {
    child = children.first;
  } else if (children.length > 1) {
    child = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget box = Container(
    width: width,
    height: height,
    padding: padding > 0 ? EdgeInsets.all(padding) : null,
    margin: margin > 0 ? EdgeInsets.all(margin) : null,
    decoration: BoxDecoration(
      color: bgToken != null ? renderContext.theme.resolveColor(bgToken) : null,
      border:
          borderToken != null
              ? Border.all(color: renderContext.theme.resolveColor(borderToken))
              : null,
      borderRadius:
          borderRadius > 0 ? BorderRadius.circular(borderRadius) : null,
    ),
    child: child,
  );

  if (component.action != null) {
    box = InkWell(
      borderRadius:
          borderRadius > 0 ? BorderRadius.circular(borderRadius) : null,
      onTap:
          () => renderContext.actionDispatcher.dispatch(
            component.action!,
            componentId: component.id,
            screenId: renderContext.screenId,
          ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: box,
      ),
    );
  }

  return box;
}
