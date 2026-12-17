import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pulse_contract/pulse_contract.dart';

import '../component_registry.dart';
import '../pulse_config.dart';

Widget buildPulseList(
  BuildContext context,
  PulseComponent component,
  PulseRenderContext renderContext,
) {
  return _PulseListWidget(component: component, renderContext: renderContext);
}

class _PulseListWidget extends StatefulWidget {
  const _PulseListWidget({
    required this.component,
    required this.renderContext,
  });

  final PulseComponent component;
  final PulseRenderContext renderContext;

  @override
  State<_PulseListWidget> createState() => _PulseListWidgetState();
}

class _PulseListWidgetState extends State<_PulseListWidget> {
  List<Map<String, dynamic>>? _items;
  bool _loading = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  @override
  void didUpdateWidget(covariant _PulseListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.component != widget.component ||
        oldWidget.renderContext.screenId != widget.renderContext.screenId) {
      _loadItems();
    }
  }

  @override
  void dispose() {
    ++_requestId;
    super.dispose();
  }

  void _loadItems() {
    final requestId = ++_requestId;
    final props = widget.component.props;
    if (props['items'] is List) {
      final rawItems = props['items'] as List;
      _items = rawItems
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _loading = false;
      return;
    }

    final providerName = props['provider'] as String?;
    if (providerName == null) {
      _items = const [];
      _loading = false;
      return;
    }

    final provider = widget.renderContext.getDataProvider(providerName);
    if (provider == null) {
      widget.renderContext.onDiagnostic?.call(
        PulseDiagnostic(
          code: 'MISSING_DATA_PROVIDER',
          message: 'No data provider registered for "$providerName".',
          severity: DiagnosticSeverity.warning,
          componentId: widget.component.id,
          screenId: widget.renderContext.screenId,
        ),
      );
      _items = const [];
      _loading = false;
      return;
    }

    final FutureOr<List<Map<String, dynamic>>> result;
    try {
      result = provider(widget.renderContext.screenId);
    } catch (err) {
      widget.renderContext.onDiagnostic?.call(
        PulseDiagnostic(
          code: 'DATA_PROVIDER_ERROR',
          message: 'Data provider "$providerName" failed: $err',
          severity: DiagnosticSeverity.error,
          componentId: widget.component.id,
          screenId: widget.renderContext.screenId,
        ),
      );
      _items = const [];
      _loading = false;
      return;
    }

    if (result is Future<List<Map<String, dynamic>>>) {
      _loading = true;
      _items = null;
      result.then(
        (data) {
          if (!mounted || requestId != _requestId) return;
          setState(() {
            _items = data;
            _loading = false;
          });
        },
        onError: (Object err) {
          if (!mounted || requestId != _requestId) return;
          widget.renderContext.onDiagnostic?.call(
            PulseDiagnostic(
              code: 'DATA_PROVIDER_ERROR',
              message: 'Data provider "$providerName" failed: $err',
              severity: DiagnosticSeverity.error,
              componentId: widget.component.id,
              screenId: widget.renderContext.screenId,
            ),
          );
          setState(() {
            _items = const [];
            _loading = false;
          });
        },
      );
    } else {
      _items = result;
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final items = _items ?? const [];
    final props = widget.component.props;
    final emptyRaw = props['emptyText'];

    if (items.isEmpty) {
      if (emptyRaw == null) {
        return const SizedBox.shrink();
      }
      final emptyText = widget.renderContext.resolveText(
        context,
        emptyRaw,
        componentId: widget.component.id,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          emptyText,
          style: widget.renderContext.theme
              .resolveTextStyle('text.body')
              .copyWith(
                color: widget.renderContext.theme.resolveColor(
                  'color.textSecondary',
                ),
              ),
        ),
      );
    }

    final template = widget.component.itemTemplate;
    if (template == null) {
      return const SizedBox.shrink();
    }

    final spacing = widget.renderContext.theme.resolveSpacing(
      props['spacing'] as String?,
      fallback: widget.renderContext.theme.resolveSpacing(
        'space.sm',
        fallback: 8,
      ),
    );

    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0 && spacing > 0) {
        children.add(SizedBox(height: spacing));
      }
      final itemCtx = widget.renderContext.withItemData(items[i]);
      children.add(itemCtx.buildComponent(context, template));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
