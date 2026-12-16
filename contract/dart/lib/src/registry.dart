/// Type registry and effective minimum SDK calculation (C-11).
library;

class ComponentTypeEntry {
  const ComponentTypeEntry({
    required this.type,
    required this.minSdk,
    required this.allowsChildren,
    required this.requiresItemTemplate,
  });

  final String type;
  final String minSdk;
  final bool allowsChildren;
  final bool requiresItemTemplate;
}

class ActionTypeEntry {
  const ActionTypeEntry({
    required this.type,
    required this.minSdk,
    this.allowedOnComponents,
  });

  final String type;
  final String minSdk;
  final List<String>? allowedOnComponents;
}

class TypeRegistry {
  static const Map<String, ComponentTypeEntry> components = {
    'text': ComponentTypeEntry(
      type: 'text',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: false,
    ),
    'image': ComponentTypeEntry(
      type: 'image',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: false,
    ),
    'button': ComponentTypeEntry(
      type: 'button',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: false,
    ),
    'card': ComponentTypeEntry(
      type: 'card',
      minSdk: '1.0.0',
      allowsChildren: true,
      requiresItemTemplate: false,
    ),
    'column': ComponentTypeEntry(
      type: 'column',
      minSdk: '1.0.0',
      allowsChildren: true,
      requiresItemTemplate: false,
    ),
    'row': ComponentTypeEntry(
      type: 'row',
      minSdk: '1.0.0',
      allowsChildren: true,
      requiresItemTemplate: false,
    ),
    'container': ComponentTypeEntry(
      type: 'container',
      minSdk: '1.0.0',
      allowsChildren: true,
      requiresItemTemplate: false,
    ),
    'list': ComponentTypeEntry(
      type: 'list',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: true,
    ),
    'divider': ComponentTypeEntry(
      type: 'divider',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: false,
    ),
    'banner': ComponentTypeEntry(
      type: 'banner',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: false,
    ),
  };

  static const Map<String, ActionTypeEntry> actions = {
    'navigate': ActionTypeEntry(type: 'navigate', minSdk: '1.0.0'),
    'external_url': ActionTypeEntry(type: 'external_url', minSdk: '1.0.0'),
    'host_action': ActionTypeEntry(type: 'host_action', minSdk: '1.0.0'),
    'dismiss': ActionTypeEntry(
      type: 'dismiss',
      minSdk: '1.0.0',
      allowedOnComponents: ['banner'],
    ),
  };

  static bool isKnownComponentType(String type) => components.containsKey(type);

  static bool isKnownActionType(String type) => actions.containsKey(type);
}

final RegExp _semverRe = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');

List<int> parseSemver(String version) {
  final match = _semverRe.firstMatch(version);
  if (match == null) {
    throw FormatException('Invalid semver string: "$version"');
  }
  return [
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  ];
}

int compareSemver(String a, String b) {
  final pa = parseSemver(a);
  final pb = parseSemver(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i] - pb[i];
  }
  return 0;
}

String maxSemver(Iterable<String?> versions) {
  String? highest;
  for (final v in versions) {
    if (v == null) continue;
    if (highest == null || compareSemver(v, highest) > 0) {
      highest = v;
    }
  }
  return highest ?? '1.0.0';
}

/// C-11: Effective minimum SDK is the higher of the component type minimum,
/// the action type minimum (if present), and the instance `minSdk`.
/// Returns `null` if the component type or action type is unknown.
String? getEffectiveMinSdk({
  required String componentType,
  String? instanceMinSdk,
  String? actionType,
}) {
  final compEntry = TypeRegistry.components[componentType];
  if (compEntry == null) return null;

  String? actionMinSdk;
  if (actionType != null) {
    final actionEntry = TypeRegistry.actions[actionType];
    if (actionEntry == null) return null;
    actionMinSdk = actionEntry.minSdk;
  }

  return maxSemver([compEntry.minSdk, actionMinSdk, instanceMinSdk]);
}

bool isComponentSupported({
  required String componentType,
  required String sdkVersion,
  String? instanceMinSdk,
  String? actionType,
}) {
  final effectiveMin = getEffectiveMinSdk(
    componentType: componentType,
    instanceMinSdk: instanceMinSdk,
    actionType: actionType,
  );
  if (effectiveMin == null) return false;
  return compareSemver(effectiveMin, sdkVersion) <= 0;
}
