import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseColumn(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final spacing = renderContext.theme.resolveSpacing(
    props['spacing'] as String?,
    fallback: 0,
  );
  final padding = renderContext.theme.resolveSpacing(
    props['padding'] as String?,
    fallback: 0,
  );
  final crossAlign = _parseCrossAlign(props['align'] as String?);
  final mainAlign = _parseMainAlign(props['mainAlign'] as String?);

  final rawChildren = component.children ?? const [];
  final children = <Widget>[];
  for (var i = 0; i < rawChildren.length; i++) {
    if (i > 0 && spacing > 0) {
      children.add(SizedBox(height: spacing));
    }
    children.add(renderContext.buildComponent(context, rawChildren[i]));
  }

  Widget col = Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: crossAlign,
    mainAxisAlignment: mainAlign,
    children: children,
  );

  if (padding > 0) {
    col = Padding(padding: EdgeInsets.all(padding), child: col);
  }

  if (component.action != null) {
    col = InkWell(
      onTap:
          () => renderContext.actionDispatcher.dispatch(
            component.action!,
            componentId: component.id,
            screenId: renderContext.screenId,
          ),
      child: col,
    );
  }

  return col;
}

CrossAxisAlignment _parseCrossAlign(String? align) {
  switch (align) {
    case 'center':
      return CrossAxisAlignment.center;
    case 'end':
      return CrossAxisAlignment.end;
    case 'stretch':
      return CrossAxisAlignment.stretch;
    case 'start':
    default:
      return CrossAxisAlignment.start;
  }
}

MainAxisAlignment _parseMainAlign(String? align) {
  switch (align) {
    case 'center':
      return MainAxisAlignment.center;
    case 'end':
      return MainAxisAlignment.end;
    case 'spaceBetween':
      return MainAxisAlignment.spaceBetween;
    case 'spaceAround':
      return MainAxisAlignment.spaceAround;
    case 'spaceEvenly':
      return MainAxisAlignment.spaceEvenly;
    case 'start':
    default:
      return MainAxisAlignment.start;
  }
}
