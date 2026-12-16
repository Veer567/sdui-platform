import { readFileSync } from 'node:fs';
import Ajv, { type ErrorObject, type ValidateFunction } from 'ajv';
import { isKnownActionType, isKnownComponentType } from './registry.js';
import {
  CONTRACT_LIMITS,
  type ValidationIssue,
  type ValidationResult,
  type ValidationStats,
} from './types.js';

function loadSchema(relativePath: string): Record<string, unknown> {
  const url = new URL(`../schemas/${relativePath}`, import.meta.url);
  return JSON.parse(readFileSync(url, 'utf8')) as Record<string, unknown>;
}

const SCHEMA_FILES = [
  'defs.schema.json',
  'localized-text.schema.json',
  'tokens.schema.json',
  'actions/navigate.schema.json',
  'actions/external-url.schema.json',
  'actions/host-action.schema.json',
  'actions/dismiss.schema.json',
  'actions/action.schema.json',
  'components/text.schema.json',
  'components/image.schema.json',
  'components/button.schema.json',
  'components/card.schema.json',
  'components/column.schema.json',
  'components/row.schema.json',
  'components/container.schema.json',
  'components/list.schema.json',
  'components/divider.schema.json',
  'components/banner.schema.json',
  'components/component.schema.json',
  'screen.schema.json',
];

function createScreenValidator(): ValidateFunction {
  const AjvConstructor = Ajv as unknown as new (opts?: Record<string, unknown>) => {
    addSchema: (schema: Record<string, unknown>) => void;
    getSchema: (id: string) => ValidateFunction | undefined;
  };
  const ajv = new AjvConstructor({
    allErrors: true,
    strict: false,
  });
  for (const file of SCHEMA_FILES) {
    ajv.addSchema(loadSchema(file));
  }
  const validate = ajv.getSchema('https://pulse.sdui/schemas/screen.schema.json');
  if (!validate) {
    throw new Error('Failed to compile screen.schema.json');
  }
  return validate;
}

const validateScreenSchema = createScreenValidator();

const MUSTACHE_RE = /\{\{([^}]*)\}\}/g;
const VALID_BINDING_INNER_RE = /^item\.[a-zA-Z0-9_]+$/;

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function resolveNearestComponentId(root: unknown, instancePath: string): string | undefined {
  if (!isPlainObject(root) || !instancePath.startsWith('/')) {
    return undefined;
  }
  const segments = instancePath.slice(1).split('/').filter(Boolean);
  let current: unknown = root;
  let nearestId: string | undefined;

  if (isPlainObject(current) && typeof current.id === 'string') {
    nearestId = current.id;
  }

  for (const seg of segments) {
    if (Array.isArray(current)) {
      const idx = Number(seg);
      if (Number.isInteger(idx) && idx >= 0 && idx < current.length) {
        current = current[idx];
      } else {
        break;
      }
    } else if (isPlainObject(current)) {
      current = current[seg];
    } else {
      break;
    }
    if (
      isPlainObject(current) &&
      typeof current.id === 'string' &&
      typeof current.type === 'string'
    ) {
      nearestId = current.id;
    }
  }
  return nearestId;
}

function checkUrl(
  rawUrl: unknown,
  path: string,
  field: string,
  componentId: string | undefined,
  issues: ValidationIssue[],
): void {
  if (typeof rawUrl !== 'string') return;
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    issues.push({
      code: 'INVALID_URL',
      message: `Component "${componentId ?? 'unknown'}" has an invalid URL at ${field}: "${rawUrl}".`,
      severity: 'fatal',
      path,
      componentId,
      field,
    });
    return;
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    issues.push({
      code: 'DISALLOWED_URL_SCHEME',
      message: `Component "${componentId ?? 'unknown'}" uses disallowed URL scheme "${parsed.protocol}" at ${field}; only http and https are allowed.`,
      severity: 'fatal',
      path,
      componentId,
      field,
    });
  }
}

function checkBindingsInValue(
  value: unknown,
  path: string,
  field: string,
  componentId: string | undefined,
  issues: ValidationIssue[],
): void {
  if (typeof value === 'string') {
    MUSTACHE_RE.lastIndex = 0;
    let match: RegExpExecArray | null;
    while ((match = MUSTACHE_RE.exec(value)) !== null) {
      const inner = match[1] ?? '';
      if (!VALID_BINDING_INNER_RE.test(inner)) {
        issues.push({
          code: 'DISALLOWED_EXPRESSION',
          message: `Component "${componentId ?? 'unknown'}" contains disallowed expression "{{${inner}}}" at ${field}; only plain "{{item.field}}" lookups are allowed.`,
          severity: 'fatal',
          path,
          componentId,
          field,
        });
      }
    }
    return;
  }
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i++) {
      checkBindingsInValue(value[i], `${path}/${i}`, `${field}[${i}]`, componentId, issues);
    }
    return;
  }
  if (isPlainObject(value)) {
    for (const [k, v] of Object.entries(value)) {
      checkBindingsInValue(v, `${path}/${k}`, `${field}.${k}`, componentId, issues);
    }
  }
}

interface TreeWalkState {
  componentCount: number;
  maxDepth: number;
  seenIds: Set<string>;
  unknownTypePaths: Set<string>;
  unknownActionPaths: Set<string>;
  countLimitReported: boolean;
  depthLimitReported: boolean;
}

function walkComponentTree(
  node: unknown,
  path: string,
  depth: number,
  state: TreeWalkState,
  issues: ValidationIssue[],
): void {
  if (!isPlainObject(node)) {
    return;
  }

  state.componentCount += 1;
  if (depth > state.maxDepth) {
    state.maxDepth = depth;
  }

  const componentId = typeof node.id === 'string' && node.id.length > 0 ? node.id : undefined;

  if (depth > CONTRACT_LIMITS.maxDepth && !state.depthLimitReported) {
    state.depthLimitReported = true;
    issues.push({
      code: 'MAX_DEPTH_EXCEEDED',
      message: `Component "${componentId ?? 'unknown'}" exceeds maximum nesting depth of ${CONTRACT_LIMITS.maxDepth} (depth ${depth}).`,
      severity: 'fatal',
      path,
      componentId,
    });
  }

  if (state.componentCount > CONTRACT_LIMITS.maxComponentCount && !state.countLimitReported) {
    state.countLimitReported = true;
    issues.push({
      code: 'COMPONENT_COUNT_EXCEEDED',
      message: `Screen exceeds maximum component count of ${CONTRACT_LIMITS.maxComponentCount}.`,
      severity: 'fatal',
      path,
      componentId,
    });
  }

  if (componentId !== undefined) {
    if (state.seenIds.has(componentId)) {
      issues.push({
        code: 'DUPLICATE_COMPONENT_ID',
        message: `Duplicate component ID "${componentId}" at ${path}; component IDs must be unique within a screen.`,
        severity: 'fatal',
        path: `${path}/id`,
        componentId,
        field: 'id',
      });
    } else {
      state.seenIds.add(componentId);
    }
  }

  if (typeof node.type === 'string' && !isKnownComponentType(node.type)) {
    const typePath = `${path}/type`;
    state.unknownTypePaths.add(typePath);
    issues.push({
      code: 'UNKNOWN_COMPONENT_TYPE',
      message: `Unknown component type "${node.type}" on component "${componentId ?? 'unknown'}".`,
      severity: 'non_fatal',
      path: typePath,
      componentId,
      field: 'type',
    });
  }

  if (isPlainObject(node.action) && typeof node.action.type === 'string') {
    if (!isKnownActionType(node.action.type)) {
      const actionTypePath = `${path}/action/type`;
      state.unknownActionPaths.add(actionTypePath);
      issues.push({
        code: 'UNKNOWN_ACTION_TYPE',
        message: `Unknown action type "${node.action.type}" on component "${componentId ?? 'unknown'}".`,
        severity: 'non_fatal',
        path: actionTypePath,
        componentId,
        field: 'action.type',
      });
    } else if (node.action.type === 'external_url') {
      checkUrl(node.action.url, `${path}/action/url`, 'action.url', componentId, issues);
    }
  }

  if (node.type === 'image' && isPlainObject(node.props)) {
    checkUrl(node.props.url, `${path}/props/url`, 'props.url', componentId, issues);
  }

  if (isPlainObject(node.props)) {
    checkBindingsInValue(node.props, `${path}/props`, 'props', componentId, issues);
  }

  if (Array.isArray(node.children)) {
    for (let i = 0; i < node.children.length; i++) {
      walkComponentTree(node.children[i], `${path}/children/${i}`, depth + 1, state, issues);
    }
  }

  if (node.fallback !== undefined) {
    walkComponentTree(node.fallback, `${path}/fallback`, depth + 1, state, issues);
  }

  if (node.itemTemplate !== undefined) {
    walkComponentTree(node.itemTemplate, `${path}/itemTemplate`, depth + 1, state, issues);
  }
}

function formatAjvError(err: ErrorObject, root: unknown): ValidationIssue {
  const path = err.instancePath || '/';
  const componentId = resolveNearestComponentId(root, path);

  let field = path.split('/').filter(Boolean).join('.');
  let detail = err.message ?? 'Schema validation failed';

  if (err.keyword === 'required' && typeof err.params.missingProperty === 'string') {
    const missing = err.params.missingProperty;
    field = field ? `${field}.${missing}` : missing;
    detail = `Missing required property "${missing}"`;
  } else if (
    err.keyword === 'additionalProperties' &&
    typeof err.params.additionalProperty === 'string'
  ) {
    const extra = err.params.additionalProperty;
    field = field ? `${field}.${extra}` : extra;
    detail = `Unknown property "${extra}" is not allowed`;
  }

  const prefix = componentId ? `Component "${componentId}"` : 'Screen';
  return {
    code: 'SCHEMA_VALIDATION_ERROR',
    message: `${prefix} at ${field || '/'}: ${detail}.`,
    severity: 'fatal',
    path,
    componentId,
    field: field || undefined,
  };
}

function shouldIgnoreAjvError(err: ErrorObject, state: TreeWalkState): boolean {
  // Non-fatal unknown component/action types are already reported by walkComponentTree.
  if (err.keyword === 'enum' && state.unknownTypePaths.has(err.instancePath)) {
    return true;
  }
  if (err.keyword === 'enum' && state.unknownActionPaths.has(err.instancePath)) {
    return true;
  }
  // Ajv emits an `if` error alongside the `then` error; keep the specific `then` error.
  if (err.keyword === 'if') {
    return true;
  }
  return false;
}

export function validateScreen(input: unknown): ValidationResult {
  const issues: ValidationIssue[] = [];
  let payloadBytes: number;
  let parsed: unknown = input;

  if (typeof input === 'string') {
    payloadBytes = Buffer.byteLength(input, 'utf8');
    if (payloadBytes > CONTRACT_LIMITS.maxPayloadBytes) {
      return {
        valid: false,
        hasFatalIssues: true,
        issues: [
          {
            code: 'PAYLOAD_TOO_LARGE',
            message: `Screen payload (${payloadBytes} bytes) exceeds maximum limit of ${CONTRACT_LIMITS.maxPayloadBytes} bytes (256 KB).`,
            severity: 'fatal',
            path: '/',
          },
        ],
        stats: { payloadBytes, maxDepth: 0, componentCount: 0 },
      };
    }
    try {
      parsed = JSON.parse(input) as unknown;
    } catch (err) {
      return {
        valid: false,
        hasFatalIssues: true,
        issues: [
          {
            code: 'INVALID_JSON',
            message: `Invalid JSON payload: ${err instanceof Error ? err.message : String(err)}`,
            severity: 'fatal',
            path: '/',
          },
        ],
        stats: { payloadBytes, maxDepth: 0, componentCount: 0 },
      };
    }
  } else {
    const serialized = JSON.stringify(input) ?? '';
    payloadBytes = Buffer.byteLength(serialized, 'utf8');
    if (payloadBytes > CONTRACT_LIMITS.maxPayloadBytes) {
      return {
        valid: false,
        hasFatalIssues: true,
        issues: [
          {
            code: 'PAYLOAD_TOO_LARGE',
            message: `Screen payload (${payloadBytes} bytes) exceeds maximum limit of ${CONTRACT_LIMITS.maxPayloadBytes} bytes (256 KB).`,
            severity: 'fatal',
            path: '/',
          },
        ],
        stats: { payloadBytes, maxDepth: 0, componentCount: 0 },
      };
    }
  }

  const walkState: TreeWalkState = {
    componentCount: 0,
    maxDepth: 0,
    seenIds: new Set<string>(),
    unknownTypePaths: new Set<string>(),
    unknownActionPaths: new Set<string>(),
    countLimitReported: false,
    depthLimitReported: false,
  };

  if (isPlainObject(parsed) && isPlainObject(parsed.root)) {
    walkComponentTree(parsed.root, '/root', 1, walkState, issues);
  }

  const schemaValid = validateScreenSchema(parsed);
  if (!schemaValid && validateScreenSchema.errors) {
    for (const err of validateScreenSchema.errors) {
      if (shouldIgnoreAjvError(err, walkState)) {
        continue;
      }
      issues.push(formatAjvError(err, parsed));
    }
  }

  const stats: ValidationStats = {
    payloadBytes,
    maxDepth: walkState.maxDepth,
    componentCount: walkState.componentCount,
  };

  const hasFatalIssues = issues.some((issue) => issue.severity === 'fatal');
  return {
    valid: issues.length === 0,
    hasFatalIssues,
    issues,
    stats,
  };
}
