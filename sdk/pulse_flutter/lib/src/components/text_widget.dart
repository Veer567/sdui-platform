import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseText(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final value = renderContext.resolveText(
    context,
    props['value'],
    componentId: component.id,
  );
  final styleToken = props['style'] as String?;
  final colorToken = props['color'] as String?;
  final alignStr = props['align'] as String?;
  final maxLines = props['maxLines'] as int?;

  final baseStyle = renderContext.theme.resolveTextStyle(styleToken);
  final textColor = renderContext.theme.resolveColor(
    colorToken,
    fallback: renderContext.theme.resolveColor('color.textPrimary'),
  );

  final textWidget = Text(
    value,
    style: baseStyle.copyWith(color: textColor),
    textAlign: _parseAlign(alignStr),
    maxLines: maxLines,
    overflow: maxLines != null ? TextOverflow.ellipsis : null,
  );

  if (component.action != null) {
    return Semantics(
      button: true,
      label: value,
      child: InkWell(
        onTap:
            () => renderContext.actionDispatcher.dispatch(
              component.action!,
              componentId: component.id,
              screenId: renderContext.screenId,
            ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: textWidget,
          ),
        ),
      ),
    );
  }

  return textWidget;
}

TextAlign? _parseAlign(String? align) {
  switch (align) {
    case 'left':
      return TextAlign.left;
    case 'center':
      return TextAlign.center;
    case 'right':
      return TextAlign.right;
    default:
      return null;
  }
}
