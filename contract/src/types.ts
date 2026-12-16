export const CONTRACT_LIMITS = {
  maxPayloadBytes: 262_144, // 256 KB (C-7)
  maxDepth: 12, // C-7
  maxComponentCount: 300, // C-7
} as const;

export type LocalizedText = string | Record<string, string>;

export type ComponentType =
  | 'text'
  | 'image'
  | 'button'
  | 'card'
  | 'column'
  | 'row'
  | 'container'
  | 'list'
  | 'divider'
  | 'banner';

export type ActionType = 'navigate' | 'external_url' | 'host_action' | 'dismiss';

export type FlatParams = Record<string, string | number | boolean>;

export interface NavigateAction {
  type: 'navigate';
  screenId: string;
  params?: FlatParams;
}

export interface ExternalUrlAction {
  type: 'external_url';
  url: string;
}

export interface HostAction {
  type: 'host_action';
  name: string;
  params?: FlatParams;
}

export interface DismissAction {
  type: 'dismiss';
}

export type Action = NavigateAction | ExternalUrlAction | HostAction | DismissAction;

export interface Component {
  id: string;
  type: ComponentType;
  props?: Record<string, unknown>;
  children?: Component[];
  action?: Action;
  minSdk?: string;
  fallback?: Component;
  itemTemplate?: Component;
}

export interface Screen {
  schemaVersion: 1;
  screenId: string;
  root: Component;
}

export interface TypographyToken {
  fontSize: number;
  fontWeight?: string;
  lineHeight?: number;
  fontFamily?: string;
  letterSpacing?: number;
}

export interface TokenSet {
  colors: Record<string, string>;
  typography: Record<string, TypographyToken>;
  spacing: Record<string, number>;
}

/**
 * C-12 issue severity:
 * - `fatal`: structural/schema/limit/security error; screen is rejected.
 * - `non_fatal`: unknown component or action type; SDK skips or uses fallback.
 * Both make `valid: false` on a fixture (C-10).
 */
export type IssueSeverity = 'fatal' | 'non_fatal';

export interface ValidationIssue {
  code: string;
  message: string;
  severity: IssueSeverity;
  path: string;
  componentId?: string;
  field?: string;
}

export interface ValidationStats {
  payloadBytes: number;
  maxDepth: number;
  componentCount: number;
}

export interface ValidationResult {
  valid: boolean;
  hasFatalIssues: boolean;
  issues: ValidationIssue[];
  stats: ValidationStats;
}
