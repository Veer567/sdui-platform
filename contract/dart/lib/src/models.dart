/// Typed Dart models for the Pulse Milestone 1 screen contract (C-1 to C-13).
library;

class ContractLimits {
  static const int maxPayloadBytes = 262144; // 256 KB (C-7)
  static const int maxDepth = 12; // C-7
  static const int maxComponentCount = 300; // C-7
}

enum IssueSeverity { fatal, nonFatal }

class ValidationIssue {
  const ValidationIssue({
    required this.code,
    required this.message,
    required this.severity,
    required this.path,
    this.componentId,
    this.field,
  });

  final String code;
  final String message;
  final IssueSeverity severity;
  final String path;
  final String? componentId;
  final String? field;

  Map<String, dynamic> toJson() => {
    'code': code,
    'message': message,
    'severity': severity == IssueSeverity.fatal ? 'fatal' : 'non_fatal',
    'path': path,
    if (componentId != null) 'componentId': componentId,
    if (field != null) 'field': field,
  };
}

class ValidationStats {
  const ValidationStats({
    required this.payloadBytes,
    required this.maxDepth,
    required this.componentCount,
  });

  final int payloadBytes;
  final int maxDepth;
  final int componentCount;

  Map<String, dynamic> toJson() => {
    'payloadBytes': payloadBytes,
    'maxDepth': maxDepth,
    'componentCount': componentCount,
  };
}

class ValidationResult {
  const ValidationResult({
    required this.valid,
    required this.hasFatalIssues,
    required this.issues,
    required this.stats,
  });

  final bool valid;
  final bool hasFatalIssues;
  final List<ValidationIssue> issues;
  final ValidationStats stats;

  Map<String, dynamic> toJson() => {
    'valid': valid,
    'hasFatalIssues': hasFatalIssues,
    'issues': issues.map((i) => i.toJson()).toList(),
    'stats': stats.toJson(),
  };
}

/// Represents a localized text field: either a plain string (M1) or a
/// locale-to-string map reserved for M2 (C-8).
class LocalizedText {
  const LocalizedText.plain(String value) : plain = value, locales = null;

  const LocalizedText.localized(Map<String, String> map)
    : plain = null,
      locales = map;

  factory LocalizedText.fromJson(Object json) {
    if (json is String) {
      return LocalizedText.plain(json);
    }
    if (json is Map) {
      return LocalizedText.localized(
        json.map((k, v) => MapEntry(k.toString(), v.toString())),
      );
    }
    throw FormatException('Invalid LocalizedText: $json');
  }

  final String? plain;
  final Map<String, String>? locales;

  bool get isMap => locales != null;

  Object toJson() => plain ?? locales!;
}

sealed class PulseAction {
  const PulseAction(this.type);

  final String type;

  factory PulseAction.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String;
    switch (type) {
      case 'navigate':
        return NavigateAction(
          screenId: json['screenId'] as String,
          params: (json['params'] as Map?)?.cast<String, Object>(),
        );
      case 'external_url':
        return ExternalUrlAction(url: json['url'] as String);
      case 'host_action':
        return HostAction(
          name: json['name'] as String,
          params: (json['params'] as Map?)?.cast<String, Object>(),
        );
      case 'dismiss':
        return const DismissAction();
      default:
        return UnknownAction(type, Map<String, dynamic>.from(json));
    }
  }

  Map<String, dynamic> toJson();
}

class NavigateAction extends PulseAction {
  const NavigateAction({required this.screenId, this.params})
    : super('navigate');

  final String screenId;
  final Map<String, Object>? params;

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    'screenId': screenId,
    if (params != null) 'params': params,
  };
}

class ExternalUrlAction extends PulseAction {
  const ExternalUrlAction({required this.url}) : super('external_url');

  final String url;

  @override
  Map<String, dynamic> toJson() => {'type': type, 'url': url};
}

class HostAction extends PulseAction {
  const HostAction({required this.name, this.params}) : super('host_action');

  final String name;
  final Map<String, Object>? params;

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    'name': name,
    if (params != null) 'params': params,
  };
}

class DismissAction extends PulseAction {
  const DismissAction() : super('dismiss');

  @override
  Map<String, dynamic> toJson() => {'type': type};
}

class UnknownAction extends PulseAction {
  const UnknownAction(super.type, this.raw);

  final Map<String, dynamic> raw;

  @override
  Map<String, dynamic> toJson() => raw;
}

class PulseComponent {
  const PulseComponent({
    required this.id,
    required this.type,
    this.props = const {},
    this.children,
    this.action,
    this.minSdk,
    this.fallback,
    this.itemTemplate,
  });

  factory PulseComponent.fromJson(Map<String, dynamic> json) {
    return PulseComponent(
      id: json['id'] as String,
      type: json['type'] as String,
      props:
          json['props'] is Map
              ? Map<String, dynamic>.from(json['props'] as Map)
              : const {},
      children:
          json['children'] is List
              ? (json['children'] as List)
                  .map(
                    (c) => PulseComponent.fromJson(
                      Map<String, dynamic>.from(c as Map),
                    ),
                  )
                  .toList()
              : null,
      action:
          json['action'] is Map
              ? PulseAction.fromJson(
                Map<String, dynamic>.from(json['action'] as Map),
              )
              : null,
      minSdk: json['minSdk'] as String?,
      fallback:
          json['fallback'] is Map
              ? PulseComponent.fromJson(
                Map<String, dynamic>.from(json['fallback'] as Map),
              )
              : null,
      itemTemplate:
          json['itemTemplate'] is Map
              ? PulseComponent.fromJson(
                Map<String, dynamic>.from(json['itemTemplate'] as Map),
              )
              : null,
    );
  }

  final String id;
  final String type;
  final Map<String, dynamic> props;
  final List<PulseComponent>? children;
  final PulseAction? action;
  final String? minSdk;
  final PulseComponent? fallback;
  final PulseComponent? itemTemplate;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    if (props.isNotEmpty) 'props': props,
    if (children != null) 'children': children!.map((c) => c.toJson()).toList(),
    if (action != null) 'action': action!.toJson(),
    if (minSdk != null) 'minSdk': minSdk,
    if (fallback != null) 'fallback': fallback!.toJson(),
    if (itemTemplate != null) 'itemTemplate': itemTemplate!.toJson(),
  };
}

class PulseScreen {
  const PulseScreen({
    required this.schemaVersion,
    required this.screenId,
    required this.root,
  });

  factory PulseScreen.fromJson(Map<String, dynamic> json) {
    return PulseScreen(
      schemaVersion: json['schemaVersion'] as int,
      screenId: json['screenId'] as String,
      root: PulseComponent.fromJson(
        Map<String, dynamic>.from(json['root'] as Map),
      ),
    );
  }

  final int schemaVersion;
  final String screenId;
  final PulseComponent root;

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'screenId': screenId,
    'root': root.toJson(),
  };
}

class TypographyToken {
  const TypographyToken({
    required this.fontSize,
    this.fontWeight,
    this.lineHeight,
    this.fontFamily,
    this.letterSpacing,
  });

  factory TypographyToken.fromJson(Map<String, dynamic> json) {
    return TypographyToken(
      fontSize: (json['fontSize'] as num).toDouble(),
      fontWeight: json['fontWeight'] as String?,
      lineHeight: (json['lineHeight'] as num?)?.toDouble(),
      fontFamily: json['fontFamily'] as String?,
      letterSpacing: (json['letterSpacing'] as num?)?.toDouble(),
    );
  }

  final double fontSize;
  final String? fontWeight;
  final double? lineHeight;
  final String? fontFamily;
  final double? letterSpacing;
}

class TokenSet {
  const TokenSet({
    required this.colors,
    required this.typography,
    required this.spacing,
  });

  factory TokenSet.fromJson(Map<String, dynamic> json) {
    final colorsRaw = json['colors'] as Map<String, dynamic>;
    final typoRaw = json['typography'] as Map<String, dynamic>;
    final spacingRaw = json['spacing'] as Map<String, dynamic>;

    return TokenSet(
      colors: colorsRaw.map((k, v) => MapEntry(k, v as String)),
      typography: typoRaw.map(
        (k, v) => MapEntry(
          k,
          TypographyToken.fromJson(Map<String, dynamic>.from(v as Map)),
        ),
      ),
      spacing: spacingRaw.map((k, v) => MapEntry(k, (v as num).toDouble())),
    );
  }

  final Map<String, String> colors;
  final Map<String, TypographyToken> typography;
  final Map<String, double> spacing;
}
