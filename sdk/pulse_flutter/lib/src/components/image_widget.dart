import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseImage(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  final props = component.props;
  final url = props['url'] as String? ?? '';
  final altRaw = props['alt'];
  final alt =
      altRaw != null
          ? renderContext.resolveText(
            context,
            altRaw,
            componentId: component.id,
          )
          : null;
  final width = (props['width'] as num?)?.toDouble();
  final height = (props['height'] as num?)?.toDouble();
  final fit = _parseFit(props['fit'] as String?);
  final borderRadius = (props['borderRadius'] as num?)?.toDouble() ?? 0;

  Widget image = Image.network(
    url,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, __, ___) {
      return Container(
        width: width ?? 120,
        height: height ?? 120,
        color: renderContext.theme.resolveColor('color.border'),
        alignment: Alignment.center,
        child: Icon(
          Icons.image_not_supported_outlined,
          color: renderContext.theme.resolveColor('color.textSecondary'),
        ),
      );
    },
  );

  if (borderRadius > 0) {
    image = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: image,
    );
  }

  if (component.action != null) {
    image = InkWell(
      onTap:
          () => renderContext.actionDispatcher.dispatch(
            component.action!,
            componentId: component.id,
            screenId: renderContext.screenId,
          ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: image,
      ),
    );
  }

  return Semantics(
    image: true,
    button: component.action != null,
    label: alt ?? '',
    child: image,
  );
}

BoxFit _parseFit(String? fit) {
  switch (fit) {
    case 'contain':
      return BoxFit.contain;
    case 'fill':
      return BoxFit.fill;
    case 'fitWidth':
      return BoxFit.fitWidth;
    case 'fitHeight':
      return BoxFit.fitHeight;
    case 'cover':
    default:
      return BoxFit.cover;
  }
}
