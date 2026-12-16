import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseDivider(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final color = renderContext.theme.resolveColor(
    props['color'] as String?,
    fallback: renderContext.theme.resolveColor('color.border'),
  );
  final thickness = (props['thickness'] as num?)?.toDouble() ?? 1;
  final spacing = renderContext.theme.resolveSpacing(
    props['spacing'] as String?,
    fallback: 0,
  );

  return Padding(
    padding: EdgeInsets.symmetric(vertical: spacing),
    child: Divider(color: color, thickness: thickness, height: thickness),
  );
}
