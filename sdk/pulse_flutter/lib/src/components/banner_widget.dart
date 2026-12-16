import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';

Widget buildPulseBanner(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  return ListenableBuilder(
    listenable: renderContext.bannerStore,
    builder: (context, _) {
      if (renderContext.bannerStore.isDismissed(component.id)) {
        return const SizedBox.shrink();
      }

      final props = component.props;
      final title = renderContext.resolveText(
        context,
        props['title'],
        componentId: component.id,
      );
      final messageRaw = props['message'];
      final message =
          messageRaw != null
              ? renderContext.resolveText(
                context,
                messageRaw,
                componentId: component.id,
              )
              : null;
      final variant = props['variant'] as String? ?? 'info';
      final dismissible = props['dismissible'] as bool? ?? false;

      final bgColor = _bannerBgColor(variant, renderContext);
      final fgColor = renderContext.theme.resolveColor('color.textPrimary');

      Widget content = Container(
        padding: EdgeInsets.all(
          renderContext.theme.resolveSpacing('space.md', fallback: 12),
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: renderContext.theme.resolveColor('color.border'),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: renderContext.theme
                        .resolveTextStyle('text.title')
                        .copyWith(color: fgColor),
                  ),
                  if (message != null && message.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: renderContext.theme
                          .resolveTextStyle('text.body')
                          .copyWith(color: fgColor),
                    ),
                  ],
                ],
              ),
            ),
            if (dismissible)
              Semantics(
                button: true,
                label: 'Dismiss $title',
                child: IconButton(
                  tooltip: 'Dismiss',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(Icons.close, color: fgColor),
                  onPressed: () {
                    renderContext.bannerStore.dismiss(component.id);
                  },
                ),
              ),
          ],
        ),
      );

      if (component.action != null) {
        content = Semantics(
          button: true,
          label: title,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap:
                () => renderContext.actionDispatcher.dispatch(
                  component.action!,
                  componentId: component.id,
                  screenId: renderContext.screenId,
                ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: content,
            ),
          ),
        );
      }

      return content;
    },
  );
}

Color _bannerBgColor(String variant, PulseRenderContext renderContext) {
  switch (variant) {
    case 'error':
      return renderContext.theme
          .resolveColor('color.error')
          .withValues(alpha: 0.14);
    case 'warning':
      return const Color(0xFFFFF4E5);
    case 'success':
      return const Color(0xFFE6F4EA);
    case 'info':
    default:
      return renderContext.theme.resolveColor(
        'color.info',
        fallback: const Color(0xFFE8F0FE),
      );
  }
}
