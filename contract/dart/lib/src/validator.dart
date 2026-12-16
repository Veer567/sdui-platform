import 'dart:convert';

import 'models.dart';
import 'registry.dart';

final RegExp _screenIdRe = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _componentIdRe = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]*$');
final RegExp _semverRe = RegExp(r'^\d+\.\d+\.\d+$');
final RegExp _colorTokenRe = RegExp(r'^color\.[a-z][a-zA-Z0-9_.-]*$');
final RegExp _textTokenRe = RegExp(r'^text\.[a-z][a-zA-Z0-9_.-]*$');
final RegExp _spaceTokenRe = RegExp(r'^space\.[a-z][a-zA-Z0-9_.-]*$');
final RegExp _localeKeyRe = RegExp(r'^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$');
final RegExp _providerOrHostActionRe = RegExp(r'^[a-zA-Z0-9_.-]+$');
final RegExp _httpUrlRe = RegExp(r'^https?://[^\s/$.?#].[^\s]*$');
final RegExp _mustacheRe = RegExp(r'\{\{([^}]*)\}\}');
final RegExp _validBindingInnerRe = RegExp(r'^item\.[a-zA-Z0-9_]+$');
final RegExp _hexColorRe = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');

const Set<String> _allowedComponentKeys = {
  'id',
  'type',
  'props',
  'children',
  'action',
  'minSdk',
  'fallback',
  'itemTemplate',
};

const Set<String> _allowedEnvelopeKeys = {'schemaVersion', 'screenId', 'root'};

class _WalkState {
  int componentCount = 0;
  int maxDepth = 0;
  final Set<String> seenIds = <String>{};
  bool countLimitReported = false;
  bool depthLimitReported = false;
}

ValidationResult validateScreen(Object? input) {
  final issues = <ValidationIssue>[];
  late int payloadBytes;
  Object? parsed = input;

  if (input is String) {
    payloadBytes = utf8.encode(input).length;
    if (payloadBytes > ContractLimits.maxPayloadBytes) {
      return ValidationResult(
        valid: false,
        hasFatalIssues: true,
        issues: [
          ValidationIssue(
            code: 'PAYLOAD_TOO_LARGE',
            message:
                'Screen payload ($payloadBytes bytes) exceeds maximum limit of ${ContractLimits.maxPayloadBytes} bytes (256 KB).',
            severity: IssueSeverity.fatal,
            path: '/',
          ),
        ],
        stats: ValidationStats(
          payloadBytes: payloadBytes,
          maxDepth: 0,
          componentCount: 0,
        ),
      );
    }
    try {
      parsed = jsonDecode(input);
    } on FormatException catch (e) {
      return ValidationResult(
        valid: false,
        hasFatalIssues: true,
        issues: [
          ValidationIssue(
            code: 'INVALID_JSON',
            message: 'Invalid JSON payload: ${e.message}',
            severity: IssueSeverity.fatal,
            path: '/',
          ),
        ],
        stats: ValidationStats(
          payloadBytes: payloadBytes,
          maxDepth: 0,
          componentCount: 0,
        ),
      );
    }
  } else {
    final encoded = jsonEncode(input);
    payloadBytes = utf8.encode(encoded).length;
    if (payloadBytes > ContractLimits.maxPayloadBytes) {
      return ValidationResult(
        valid: false,
        hasFatalIssues: true,
        issues: [
          ValidationIssue(
            code: 'PAYLOAD_TOO_LARGE',
            message:
                'Screen payload ($payloadBytes bytes) exceeds maximum limit of ${ContractLimits.maxPayloadBytes} bytes (256 KB).',
            severity: IssueSeverity.fatal,
            path: '/',
          ),
        ],
        stats: ValidationStats(
          payloadBytes: payloadBytes,
          maxDepth: 0,
          componentCount: 0,
        ),
      );
    }
  }

  final state = _WalkState();

  if (parsed is! Map<String, dynamic>) {
    issues.add(
      const ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message: 'Screen at /: must be a JSON object.',
        severity: IssueSeverity.fatal,
        path: '/',
      ),
    );
  } else {
    _validateEnvelope(parsed, state, issues);
  }

  final hasFatal = issues.any((i) => i.severity == IssueSeverity.fatal);
  return ValidationResult(
    valid: issues.isEmpty,
    hasFatalIssues: hasFatal,
    issues: issues,
    stats: ValidationStats(
      payloadBytes: payloadBytes,
      maxDepth: state.maxDepth,
      componentCount: state.componentCount,
    ),
  );
}

void _validateEnvelope(
  Map<String, dynamic> screen,
  _WalkState state,
  List<ValidationIssue> issues,
) {
  for (final key in screen.keys) {
    if (!_allowedEnvelopeKeys.contains(key)) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message: 'Screen at $key: Unknown property "$key" is not allowed.',
          severity: IssueSeverity.fatal,
          path: '/$key',
          field: key,
        ),
      );
    }
  }

  if (!screen.containsKey('schemaVersion')) {
    issues.add(
      const ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Screen at schemaVersion: Missing required property "schemaVersion".',
        severity: IssueSeverity.fatal,
        path: '/schemaVersion',
        field: 'schemaVersion',
      ),
    );
  } else {
    final sv = screen['schemaVersion'];
    if (sv is! int || sv != 1) {
      issues.add(
        const ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message: 'Screen at schemaVersion: must be integer 1.',
          severity: IssueSeverity.fatal,
          path: '/schemaVersion',
          field: 'schemaVersion',
        ),
      );
    }
  }

  if (!screen.containsKey('screenId')) {
    issues.add(
      const ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message: 'Screen at screenId: Missing required property "screenId".',
        severity: IssueSeverity.fatal,
        path: '/screenId',
        field: 'screenId',
      ),
    );
  } else {
    final sid = screen['screenId'];
    if (sid is! String ||
        sid.isEmpty ||
        sid.length > 128 ||
        !_screenIdRe.hasMatch(sid)) {
      issues.add(
        const ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Screen at screenId: must be a lowercase slug (e.g. "home" or "tech-fest").',
          severity: IssueSeverity.fatal,
          path: '/screenId',
          field: 'screenId',
        ),
      );
    }
  }

  if (!screen.containsKey('root')) {
    issues.add(
      const ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message: 'Screen at root: Missing required property "root".',
        severity: IssueSeverity.fatal,
        path: '/root',
        field: 'root',
      ),
    );
  } else {
    _validateComponent(screen['root'], '/root', 1, state, issues);
  }
}

void _validateComponent(
  Object? node,
  String path,
  int depth,
  _WalkState state,
  List<ValidationIssue> issues,
) {
  if (node is! Map<String, dynamic>) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message: 'Screen at $path: component must be an object.',
        severity: IssueSeverity.fatal,
        path: path,
      ),
    );
    return;
  }

  state.componentCount += 1;
  if (depth > state.maxDepth) {
    state.maxDepth = depth;
  }

  final rawId = node['id'];
  final componentId = rawId is String && rawId.isNotEmpty ? rawId : null;

  if (depth > ContractLimits.maxDepth && !state.depthLimitReported) {
    state.depthLimitReported = true;
    issues.add(
      ValidationIssue(
        code: 'MAX_DEPTH_EXCEEDED',
        message:
            'Component "${componentId ?? 'unknown'}" exceeds maximum nesting depth of ${ContractLimits.maxDepth} (depth $depth).',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
      ),
    );
  }

  if (state.componentCount > ContractLimits.maxComponentCount &&
      !state.countLimitReported) {
    state.countLimitReported = true;
    issues.add(
      ValidationIssue(
        code: 'COMPONENT_COUNT_EXCEEDED',
        message:
            'Screen exceeds maximum component count of ${ContractLimits.maxComponentCount}.',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
      ),
    );
  }

  // Unknown component keys
  for (final key in node.keys) {
    if (!_allowedComponentKeys.contains(key)) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" at $path/$key: Unknown property "$key" is not allowed.',
          severity: IssueSeverity.fatal,
          path: '$path/$key',
          componentId: componentId,
          field: key,
        ),
      );
    }
  }

  // ID validation & uniqueness
  if (!node.containsKey('id')) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message: 'Component at $path: Missing required property "id".',
        severity: IssueSeverity.fatal,
        path: '$path/id',
        field: 'id',
      ),
    );
  } else if (rawId is! String ||
      rawId.isEmpty ||
      rawId.length > 128 ||
      !_componentIdRe.hasMatch(rawId)) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Component at $path/id: "id" must be a non-empty alphanumeric/dash/underscore string.',
        severity: IssueSeverity.fatal,
        path: '$path/id',
        componentId: componentId,
        field: 'id',
      ),
    );
  } else {
    if (state.seenIds.contains(rawId)) {
      issues.add(
        ValidationIssue(
          code: 'DUPLICATE_COMPONENT_ID',
          message:
              'Duplicate component ID "$rawId" at $path; component IDs must be unique within a screen.',
          severity: IssueSeverity.fatal,
          path: '$path/id',
          componentId: rawId,
          field: 'id',
        ),
      );
    } else {
      state.seenIds.add(rawId);
    }
  }

  // Type validation
  final rawType = node['type'];
  String? compType;
  if (!node.containsKey('type')) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Component "${componentId ?? 'unknown'}" at $path: Missing required property "type".',
        severity: IssueSeverity.fatal,
        path: '$path/type',
        componentId: componentId,
        field: 'type',
      ),
    );
  } else if (rawType is! String) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Component "${componentId ?? 'unknown'}" at $path/type: "type" must be a string.',
        severity: IssueSeverity.fatal,
        path: '$path/type',
        componentId: componentId,
        field: 'type',
      ),
    );
  } else {
    compType = rawType;
    if (!TypeRegistry.isKnownComponentType(compType)) {
      issues.add(
        ValidationIssue(
          code: 'UNKNOWN_COMPONENT_TYPE',
          message:
              'Unknown component type "$compType" on component "${componentId ?? 'unknown'}".',
          severity: IssueSeverity.nonFatal,
          path: '$path/type',
          componentId: componentId,
          field: 'type',
        ),
      );
    }
  }

  // minSdk
  if (node.containsKey('minSdk')) {
    final minSdk = node['minSdk'];
    if (minSdk is! String || !_semverRe.hasMatch(minSdk)) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" at $path/minSdk: must be a semver string (e.g. "1.0.0").',
          severity: IssueSeverity.fatal,
          path: '$path/minSdk',
          componentId: componentId,
          field: 'minSdk',
        ),
      );
    }
  }

  // action
  if (node.containsKey('action')) {
    _validateAction(
      node['action'],
      '$path/action',
      componentId,
      compType,
      issues,
    );
  }

  // props bindings check (applies even if unknown type)
  if (node.containsKey('props')) {
    final rawProps = node['props'];
    if (rawProps is! Map<String, dynamic>) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" at $path/props: "props" must be an object.',
          severity: IssueSeverity.fatal,
          path: '$path/props',
          componentId: componentId,
          field: 'props',
        ),
      );
    } else {
      _checkBindingsInValue(
        rawProps,
        '$path/props',
        'props',
        componentId,
        issues,
      );
    }
  }

  // Type-specific structural & props validation for known M1 types
  if (compType != null && TypeRegistry.isKnownComponentType(compType)) {
    final entry = TypeRegistry.components[compType]!;

    if (node.containsKey('children') && !entry.allowsChildren) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" of type "$compType" does not allow "children".',
          severity: IssueSeverity.fatal,
          path: '$path/children',
          componentId: componentId,
          field: 'children',
        ),
      );
    }

    if (node.containsKey('itemTemplate') && !entry.requiresItemTemplate) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" of type "$compType" does not allow "itemTemplate".',
          severity: IssueSeverity.fatal,
          path: '$path/itemTemplate',
          componentId: componentId,
          field: 'itemTemplate',
        ),
      );
    }

    if (entry.requiresItemTemplate && !node.containsKey('itemTemplate')) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" of type "list" is missing required property "itemTemplate".',
          severity: IssueSeverity.fatal,
          path: '$path/itemTemplate',
          componentId: componentId,
          field: 'itemTemplate',
        ),
      );
    }

    _validateComponentProps(
      compType,
      node['props'],
      node.containsKey('props'),
      path,
      componentId,
      issues,
    );
  }

  // Recurse into children
  if (node.containsKey('children')) {
    final children = node['children'];
    if (children is! List) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" at $path/children: must be an array.',
          severity: IssueSeverity.fatal,
          path: '$path/children',
          componentId: componentId,
          field: 'children',
        ),
      );
    } else {
      for (var i = 0; i < children.length; i++) {
        _validateComponent(
          children[i],
          '$path/children/$i',
          depth + 1,
          state,
          issues,
        );
      }
    }
  }

  // Recurse into fallback
  if (node.containsKey('fallback')) {
    _validateComponent(
      node['fallback'],
      '$path/fallback',
      depth + 1,
      state,
      issues,
    );
  }

  // Recurse into itemTemplate
  if (node.containsKey('itemTemplate')) {
    _validateComponent(
      node['itemTemplate'],
      '$path/itemTemplate',
      depth + 1,
      state,
      issues,
    );
  }
}

void _validateAction(
  Object? action,
  String path,
  String? componentId,
  String? componentType,
  List<ValidationIssue> issues,
) {
  if (action is! Map<String, dynamic>) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Component "${componentId ?? 'unknown'}" at $path: action must be an object.',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
        field: 'action',
      ),
    );
    return;
  }

  final rawType = action['type'];
  if (!action.containsKey('type') || rawType is! String) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Component "${componentId ?? 'unknown'}" at $path/type: action requires a string "type".',
        severity: IssueSeverity.fatal,
        path: '$path/type',
        componentId: componentId,
        field: 'action.type',
      ),
    );
    return;
  }

  if (!TypeRegistry.isKnownActionType(rawType)) {
    issues.add(
      ValidationIssue(
        code: 'UNKNOWN_ACTION_TYPE',
        message:
            'Unknown action type "$rawType" on component "${componentId ?? 'unknown'}".',
        severity: IssueSeverity.nonFatal,
        path: '$path/type',
        componentId: componentId,
        field: 'action.type',
      ),
    );
    return;
  }

  switch (rawType) {
    case 'navigate':
      _checkAllowedKeys(
        action,
        {'type', 'screenId', 'params'},
        path,
        componentId,
        issues,
      );
      final sid = action['screenId'];
      if (!action.containsKey('screenId') ||
          sid is! String ||
          sid.isEmpty ||
          sid.length > 128 ||
          !_screenIdRe.hasMatch(sid)) {
        issues.add(
          ValidationIssue(
            code: 'SCHEMA_VALIDATION_ERROR',
            message:
                'Component "${componentId ?? 'unknown'}" at $path/screenId: navigate action requires a valid slug "screenId".',
            severity: IssueSeverity.fatal,
            path: '$path/screenId',
            componentId: componentId,
            field: 'action.screenId',
          ),
        );
      }
      if (action.containsKey('params')) {
        _validateFlatParams(
          action['params'],
          '$path/params',
          componentId,
          issues,
        );
      }
      break;

    case 'external_url':
      _checkAllowedKeys(action, {'type', 'url'}, path, componentId, issues);
      if (!action.containsKey('url') || action['url'] is! String) {
        issues.add(
          ValidationIssue(
            code: 'SCHEMA_VALIDATION_ERROR',
            message:
                'Component "${componentId ?? 'unknown'}" at $path/url: external_url action requires a string "url".',
            severity: IssueSeverity.fatal,
            path: '$path/url',
            componentId: componentId,
            field: 'action.url',
          ),
        );
      } else {
        _checkUrl(
          action['url'] as String,
          '$path/url',
          'action.url',
          componentId,
          issues,
        );
      }
      break;

    case 'host_action':
      _checkAllowedKeys(
        action,
        {'type', 'name', 'params'},
        path,
        componentId,
        issues,
      );
      final name = action['name'];
      if (!action.containsKey('name') ||
          name is! String ||
          name.isEmpty ||
          name.length > 128 ||
          !_providerOrHostActionRe.hasMatch(name)) {
        issues.add(
          ValidationIssue(
            code: 'SCHEMA_VALIDATION_ERROR',
            message:
                'Component "${componentId ?? 'unknown'}" at $path/name: host_action requires a valid "name".',
            severity: IssueSeverity.fatal,
            path: '$path/name',
            componentId: componentId,
            field: 'action.name',
          ),
        );
      }
      if (action.containsKey('params')) {
        _validateFlatParams(
          action['params'],
          '$path/params',
          componentId,
          issues,
        );
      }
      break;

    case 'dismiss':
      _checkAllowedKeys(action, {'type'}, path, componentId, issues);
      if (componentType != 'banner') {
        issues.add(
          ValidationIssue(
            code: 'SCHEMA_VALIDATION_ERROR',
            message:
                'Component "${componentId ?? 'unknown'}" of type "${componentType ?? 'unknown'}" cannot use "dismiss" action; dismiss is valid on banners only.',
            severity: IssueSeverity.fatal,
            path: path,
            componentId: componentId,
            field: 'action',
          ),
        );
      }
      break;
  }
}

void _validateFlatParams(
  Object? params,
  String path,
  String? componentId,
  List<ValidationIssue> issues,
) {
  if (params is! Map<String, dynamic>) {
    issues.add(
      ValidationIssue(
        code: 'SCHEMA_VALIDATION_ERROR',
        message:
            'Component "${componentId ?? 'unknown'}" at $path: params must be an object.',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
        field: 'action.params',
      ),
    );
    return;
  }
  for (final entry in params.entries) {
    final v = entry.value;
    if (v is! String && v is! num && v is! bool) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" at $path/${entry.key}: param values must be string, number, or boolean.',
          severity: IssueSeverity.fatal,
          path: '$path/${entry.key}',
          componentId: componentId,
          field: 'action.params.${entry.key}',
        ),
      );
    }
  }
}

void _validateComponentProps(
  String type,
  Object? rawProps,
  bool hasProps,
  String path,
  String? componentId,
  List<ValidationIssue> issues,
) {
  final requiresProps = const {
    'text',
    'image',
    'button',
    'list',
    'banner',
  }.contains(type);
  if (!hasProps) {
    if (requiresProps) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "$componentId" of type "$type" is missing required property "props".',
          severity: IssueSeverity.fatal,
          path: '$path/props',
          componentId: componentId,
          field: 'props',
        ),
      );
    }
    return;
  }
  if (rawProps is! Map<String, dynamic>) {
    return; // already reported
  }

  final propsPath = '$path/props';
  switch (type) {
    case 'text':
      _checkAllowedKeys(
        rawProps,
        {'value', 'style', 'color', 'align', 'maxLines'},
        propsPath,
        componentId,
        issues,
      );
      if (!rawProps.containsKey('value')) {
        _missingProp(propsPath, 'value', componentId, issues);
      } else {
        _validateLocalizedText(
          rawProps['value'],
          '$propsPath/value',
          'props.value',
          componentId,
          issues,
        );
      }
      _optionalToken(
        rawProps,
        'style',
        _textTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'color',
        _colorTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalEnum(
        rawProps,
        'align',
        const {'left', 'center', 'right'},
        propsPath,
        componentId,
        issues,
      );
      _optionalInt(
        rawProps,
        'maxLines',
        min: 1,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      break;

    case 'image':
      _checkAllowedKeys(
        rawProps,
        {'url', 'alt', 'width', 'height', 'fit', 'borderRadius'},
        propsPath,
        componentId,
        issues,
      );
      if (!rawProps.containsKey('url') || rawProps['url'] is! String) {
        _missingOrInvalidProp(
          propsPath,
          'url',
          'a string URL',
          componentId,
          issues,
        );
      } else {
        _checkUrl(
          rawProps['url'] as String,
          '$propsPath/url',
          'props.url',
          componentId,
          issues,
        );
      }
      if (rawProps.containsKey('alt')) {
        _validateLocalizedText(
          rawProps['alt'],
          '$propsPath/alt',
          'props.alt',
          componentId,
          issues,
        );
      }
      _optionalNumber(
        rawProps,
        'width',
        exclusiveMin: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      _optionalNumber(
        rawProps,
        'height',
        exclusiveMin: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      _optionalEnum(
        rawProps,
        'fit',
        const {'cover', 'contain', 'fill', 'fitWidth', 'fitHeight'},
        propsPath,
        componentId,
        issues,
      );
      _optionalNumber(
        rawProps,
        'borderRadius',
        min: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      break;

    case 'button':
      _checkAllowedKeys(
        rawProps,
        {'label', 'variant', 'disabled', 'fullWidth'},
        propsPath,
        componentId,
        issues,
      );
      if (!rawProps.containsKey('label')) {
        _missingProp(propsPath, 'label', componentId, issues);
      } else {
        _validateLocalizedText(
          rawProps['label'],
          '$propsPath/label',
          'props.label',
          componentId,
          issues,
        );
      }
      _optionalEnum(
        rawProps,
        'variant',
        const {'primary', 'secondary', 'outline', 'text'},
        propsPath,
        componentId,
        issues,
      );
      _optionalBool(rawProps, 'disabled', propsPath, componentId, issues);
      _optionalBool(rawProps, 'fullWidth', propsPath, componentId, issues);
      break;

    case 'card':
      _checkAllowedKeys(
        rawProps,
        {'padding', 'backgroundColor', 'borderRadius', 'elevation'},
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'padding',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'backgroundColor',
        _colorTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalNumber(
        rawProps,
        'borderRadius',
        min: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      _optionalNumber(
        rawProps,
        'elevation',
        min: 0,
        max: 24,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      break;

    case 'column':
    case 'row':
      _checkAllowedKeys(
        rawProps,
        {'spacing', 'padding', 'align', 'mainAlign'},
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'spacing',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'padding',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalEnum(
        rawProps,
        'align',
        const {'start', 'center', 'end', 'stretch'},
        propsPath,
        componentId,
        issues,
      );
      _optionalEnum(
        rawProps,
        'mainAlign',
        const {
          'start',
          'center',
          'end',
          'spaceBetween',
          'spaceAround',
          'spaceEvenly',
        },
        propsPath,
        componentId,
        issues,
      );
      break;

    case 'container':
      _checkAllowedKeys(
        rawProps,
        {
          'padding',
          'margin',
          'backgroundColor',
          'borderColor',
          'borderRadius',
          'width',
          'height',
        },
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'padding',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'margin',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'backgroundColor',
        _colorTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'borderColor',
        _colorTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalNumber(
        rawProps,
        'borderRadius',
        min: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      _optionalNumber(
        rawProps,
        'width',
        exclusiveMin: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      _optionalNumber(
        rawProps,
        'height',
        exclusiveMin: 0,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      break;

    case 'list':
      _checkAllowedKeys(
        rawProps,
        {'provider', 'items', 'emptyText', 'spacing'},
        propsPath,
        componentId,
        issues,
      );
      final hasProvider = rawProps.containsKey('provider');
      final hasItems = rawProps.containsKey('items');
      if (hasProvider == hasItems) {
        issues.add(
          ValidationIssue(
            code: 'SCHEMA_VALIDATION_ERROR',
            message:
                'Component "${componentId ?? 'unknown'}" at $propsPath: list must define either "provider" or "items", never both or neither.',
            severity: IssueSeverity.fatal,
            path: propsPath,
            componentId: componentId,
            field: 'props',
          ),
        );
      }
      if (hasProvider) {
        final prov = rawProps['provider'];
        if (prov is! String ||
            prov.isEmpty ||
            prov.length > 128 ||
            !_providerOrHostActionRe.hasMatch(prov)) {
          _missingOrInvalidProp(
            propsPath,
            'provider',
            'a non-empty provider name',
            componentId,
            issues,
          );
        }
      }
      if (hasItems) {
        final items = rawProps['items'];
        if (items is! List) {
          _missingOrInvalidProp(
            propsPath,
            'items',
            'an array of flat objects',
            componentId,
            issues,
          );
        } else {
          for (var i = 0; i < items.length; i++) {
            final item = items[i];
            if (item is! Map<String, dynamic>) {
              issues.add(
                ValidationIssue(
                  code: 'SCHEMA_VALIDATION_ERROR',
                  message:
                      'Component "${componentId ?? 'unknown'}" at $propsPath/items/$i: each list item must be a flat object.',
                  severity: IssueSeverity.fatal,
                  path: '$propsPath/items/$i',
                  componentId: componentId,
                  field: 'props.items',
                ),
              );
            } else {
              for (final entry in item.entries) {
                final v = entry.value;
                if (v != null && v is! String && v is! num && v is! bool) {
                  issues.add(
                    ValidationIssue(
                      code: 'SCHEMA_VALIDATION_ERROR',
                      message:
                          'Component "${componentId ?? 'unknown'}" at $propsPath/items/$i/${entry.key}: list item values must be primitive (string, number, boolean, or null).',
                      severity: IssueSeverity.fatal,
                      path: '$propsPath/items/$i/${entry.key}',
                      componentId: componentId,
                      field: 'props.items',
                    ),
                  );
                }
              }
            }
          }
        }
      }
      if (rawProps.containsKey('emptyText')) {
        _validateLocalizedText(
          rawProps['emptyText'],
          '$propsPath/emptyText',
          'props.emptyText',
          componentId,
          issues,
        );
      }
      _optionalToken(
        rawProps,
        'spacing',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      break;

    case 'divider':
      _checkAllowedKeys(
        rawProps,
        {'color', 'thickness', 'spacing'},
        propsPath,
        componentId,
        issues,
      );
      _optionalToken(
        rawProps,
        'color',
        _colorTokenRe,
        propsPath,
        componentId,
        issues,
      );
      _optionalNumber(
        rawProps,
        'thickness',
        exclusiveMin: 0,
        max: 16,
        propsPath: propsPath,
        componentId: componentId,
        issues: issues,
      );
      _optionalToken(
        rawProps,
        'spacing',
        _spaceTokenRe,
        propsPath,
        componentId,
        issues,
      );
      break;

    case 'banner':
      _checkAllowedKeys(
        rawProps,
        {'title', 'message', 'variant', 'dismissible'},
        propsPath,
        componentId,
        issues,
      );
      if (!rawProps.containsKey('title')) {
        _missingProp(propsPath, 'title', componentId, issues);
      } else {
        _validateLocalizedText(
          rawProps['title'],
          '$propsPath/title',
          'props.title',
          componentId,
          issues,
        );
      }
      if (rawProps.containsKey('message')) {
        _validateLocalizedText(
          rawProps['message'],
          '$propsPath/message',
          'props.message',
          componentId,
          issues,
        );
      }
      _optionalEnum(
        rawProps,
        'variant',
        const {'info', 'warning', 'success', 'error'},
        propsPath,
        componentId,
        issues,
      );
      _optionalBool(rawProps, 'dismissible', propsPath, componentId, issues);
      break;
  }
}

void _checkAllowedKeys(
  Map<String, dynamic> obj,
  Set<String> allowed,
  String path,
  String? componentId,
  List<ValidationIssue> issues,
) {
  for (final key in obj.keys) {
    if (!allowed.contains(key)) {
      issues.add(
        ValidationIssue(
          code: 'SCHEMA_VALIDATION_ERROR',
          message:
              'Component "${componentId ?? 'unknown'}" at $path/$key: Unknown property "$key" is not allowed.',
          severity: IssueSeverity.fatal,
          path: '$path/$key',
          componentId: componentId,
          field: key,
        ),
      );
    }
  }
}

void _missingProp(
  String propsPath,
  String propName,
  String? componentId,
  List<ValidationIssue> issues,
) {
  issues.add(
    ValidationIssue(
      code: 'SCHEMA_VALIDATION_ERROR',
      message:
          'Component "${componentId ?? 'unknown'}" at $propsPath: Missing required property "$propName".',
      severity: IssueSeverity.fatal,
      path: propsPath,
      componentId: componentId,
      field: 'props.$propName',
    ),
  );
}

void _missingOrInvalidProp(
  String propsPath,
  String propName,
  String expected,
  String? componentId,
  List<ValidationIssue> issues,
) {
  issues.add(
    ValidationIssue(
      code: 'SCHEMA_VALIDATION_ERROR',
      message:
          'Component "${componentId ?? 'unknown'}" at $propsPath/$propName: must be $expected.',
      severity: IssueSeverity.fatal,
      path: '$propsPath/$propName',
      componentId: componentId,
      field: 'props.$propName',
    ),
  );
}

void _validateLocalizedText(
  Object? val,
  String path,
  String field,
  String? componentId,
  List<ValidationIssue> issues,
) {
  if (val is String) return;
  if (val is Map<String, dynamic> && val.isNotEmpty) {
    for (final entry in val.entries) {
      if (!_localeKeyRe.hasMatch(entry.key) || entry.value is! String) {
        issues.add(
          ValidationIssue(
            code: 'SCHEMA_VALIDATION_ERROR',
            message:
                'Component "${componentId ?? 'unknown'}" at $path: localized text map must use valid locale keys and string values.',
            severity: IssueSeverity.fatal,
            path: '$path/${entry.key}',
            componentId: componentId,
            field: field,
          ),
        );
        return;
      }
    }
    return;
  }
  issues.add(
    ValidationIssue(
      code: 'SCHEMA_VALIDATION_ERROR',
      message:
          'Component "${componentId ?? 'unknown'}" at $path: must be a string or non-empty locale map.',
      severity: IssueSeverity.fatal,
      path: path,
      componentId: componentId,
      field: field,
    ),
  );
}

void _optionalToken(
  Map<String, dynamic> props,
  String key,
  RegExp pattern,
  String propsPath,
  String? componentId,
  List<ValidationIssue> issues,
) {
  if (!props.containsKey(key)) return;
  final val = props[key];
  if (val is! String || !pattern.hasMatch(val)) {
    _missingOrInvalidProp(
      propsPath,
      key,
      'a valid design token name',
      componentId,
      issues,
    );
  }
}

void _optionalEnum(
  Map<String, dynamic> props,
  String key,
  Set<String> allowed,
  String propsPath,
  String? componentId,
  List<ValidationIssue> issues,
) {
  if (!props.containsKey(key)) return;
  final val = props[key];
  if (val is! String || !allowed.contains(val)) {
    _missingOrInvalidProp(
      propsPath,
      key,
      'one of ${allowed.join(", ")}',
      componentId,
      issues,
    );
  }
}

void _optionalBool(
  Map<String, dynamic> props,
  String key,
  String propsPath,
  String? componentId,
  List<ValidationIssue> issues,
) {
  if (!props.containsKey(key)) return;
  if (props[key] is! bool) {
    _missingOrInvalidProp(propsPath, key, 'a boolean', componentId, issues);
  }
}

void _optionalInt(
  Map<String, dynamic> props,
  String key, {
  int? min,
  required String propsPath,
  required String? componentId,
  required List<ValidationIssue> issues,
}) {
  if (!props.containsKey(key)) return;
  final val = props[key];
  if (val is! int || (min != null && val < min)) {
    _missingOrInvalidProp(
      propsPath,
      key,
      'an integer >= ${min ?? 0}',
      componentId,
      issues,
    );
  }
}

void _optionalNumber(
  Map<String, dynamic> props,
  String key, {
  num? min,
  num? exclusiveMin,
  num? max,
  required String propsPath,
  required String? componentId,
  required List<ValidationIssue> issues,
}) {
  if (!props.containsKey(key)) return;
  final val = props[key];
  if (val is! num ||
      (min != null && val < min) ||
      (exclusiveMin != null && val <= exclusiveMin) ||
      (max != null && val > max)) {
    _missingOrInvalidProp(
      propsPath,
      key,
      'a valid number',
      componentId,
      issues,
    );
  }
}

void _checkUrl(
  String rawUrl,
  String path,
  String field,
  String? componentId,
  List<ValidationIssue> issues,
) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    issues.add(
      ValidationIssue(
        code: 'INVALID_URL',
        message:
            'Component "${componentId ?? 'unknown'}" has an invalid URL at $field: "$rawUrl".',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
        field: field,
      ),
    );
    return;
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') {
    issues.add(
      ValidationIssue(
        code: 'DISALLOWED_URL_SCHEME',
        message:
            'Component "${componentId ?? 'unknown'}" uses disallowed URL scheme "$scheme:" at $field; only http and https are allowed.',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
        field: field,
      ),
    );
    return;
  }
  if (!_httpUrlRe.hasMatch(rawUrl)) {
    issues.add(
      ValidationIssue(
        code: 'INVALID_URL',
        message:
            'Component "${componentId ?? 'unknown'}" has an invalid URL at $field: "$rawUrl".',
        severity: IssueSeverity.fatal,
        path: path,
        componentId: componentId,
        field: field,
      ),
    );
  }
}

void _checkBindingsInValue(
  Object? value,
  String path,
  String field,
  String? componentId,
  List<ValidationIssue> issues,
) {
  if (value is String) {
    for (final match in _mustacheRe.allMatches(value)) {
      final inner = match.group(1) ?? '';
      if (!_validBindingInnerRe.hasMatch(inner)) {
        issues.add(
          ValidationIssue(
            code: 'DISALLOWED_EXPRESSION',
            message:
                'Component "${componentId ?? 'unknown'}" contains disallowed expression "{{$inner}}" at $field; only plain "{{item.field}}" lookups are allowed.',
            severity: IssueSeverity.fatal,
            path: path,
            componentId: componentId,
            field: field,
          ),
        );
      }
    }
    return;
  }
  if (value is List) {
    for (var i = 0; i < value.length; i++) {
      _checkBindingsInValue(
        value[i],
        '$path/$i',
        '$field[$i]',
        componentId,
        issues,
      );
    }
    return;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      _checkBindingsInValue(
        entry.value,
        '$path/${entry.key}',
        '$field.${entry.key}',
        componentId,
        issues,
      );
    }
  }
}

List<ValidationIssue> validateTokenSet(Object? input) {
  final issues = <ValidationIssue>[];
  if (input is! Map<String, dynamic>) {
    return const [
      ValidationIssue(
        code: 'TOKEN_SCHEMA_ERROR',
        message: 'Token set must be an object.',
        severity: IssueSeverity.fatal,
        path: '/',
      ),
    ];
  }
  for (final req in const ['colors', 'typography', 'spacing']) {
    if (!input.containsKey(req) || input[req] is! Map) {
      issues.add(
        ValidationIssue(
          code: 'TOKEN_SCHEMA_ERROR',
          message: 'Token set missing or invalid "$req" map.',
          severity: IssueSeverity.fatal,
          path: '/$req',
        ),
      );
    }
  }
  if (input['colors'] is Map) {
    for (final e in (input['colors'] as Map).entries) {
      if (e.key is! String ||
          !_colorTokenRe.hasMatch(e.key as String) ||
          e.value is! String ||
          !_hexColorRe.hasMatch(e.value as String)) {
        issues.add(
          ValidationIssue(
            code: 'TOKEN_SCHEMA_ERROR',
            message: 'Invalid color token "${e.key}".',
            severity: IssueSeverity.fatal,
            path: '/colors/${e.key}',
          ),
        );
      }
    }
  }
  if (input['spacing'] is Map) {
    for (final e in (input['spacing'] as Map).entries) {
      if (e.key is! String ||
          !_spaceTokenRe.hasMatch(e.key as String) ||
          e.value is! num ||
          (e.value as num) < 0) {
        issues.add(
          ValidationIssue(
            code: 'TOKEN_SCHEMA_ERROR',
            message: 'Invalid spacing token "${e.key}".',
            severity: IssueSeverity.fatal,
            path: '/spacing/${e.key}',
          ),
        );
      }
    }
  }
  return issues;
}
