import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseButton(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final label = renderContext.resolveText(
    context,
    props['label'],
    componentId: component.id,
  );
  final variant = props['variant'] as String? ?? 'primary';
  final disabled = props['disabled'] as bool? ?? false;
  final fullWidth = props['fullWidth'] as bool? ?? false;

  final VoidCallback? onPressed =
      disabled
          ? null
          : () {
            if (component.action != null) {
              renderContext.actionDispatcher.dispatch(
                component.action!,
                componentId: component.id,
                screenId: renderContext.screenId,
              );
            }
          };

  final primary = renderContext.theme.resolveColor('color.primary');
  final onPrimary = renderContext.theme.resolveColor(
    'color.onPrimary',
    fallback: Colors.white,
  );
  final borderColor = renderContext.theme.resolveColor('color.border');
  final minSize = Size(fullWidth ? double.infinity : 48, 48);

  Widget button;
  switch (variant) {
    case 'secondary':
      button = FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(minimumSize: minSize),
        child: Text(label),
      );
      break;
    case 'outline':
      button = OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: minSize,
          foregroundColor: primary,
          side: BorderSide(color: borderColor),
        ),
        child: Text(label),
      );
      break;
    case 'text':
      button = TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: minSize,
          foregroundColor: primary,
        ),
        child: Text(label),
      );
      break;
    case 'primary':
    default:
      button = ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          minimumSize: minSize,
          backgroundColor: primary,
          foregroundColor: onPrimary,
        ),
        child: Text(label),
      );
      break;
  }

  return Semantics(
    button: true,
    enabled: !disabled,
    label: label,
    child: button,
  );
}
