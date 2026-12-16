import type { ActionType, ComponentType } from './types.js';

export interface ComponentTypeEntry {
  type: ComponentType;
  minSdk: string;
  allowsChildren: boolean;
  requiresItemTemplate: boolean;
}

export interface ActionTypeEntry {
  type: ActionType;
  minSdk: string;
  allowedOnComponents?: ComponentType[];
}

export interface TypeRegistry {
  components: Record<ComponentType, ComponentTypeEntry>;
  actions: Record<ActionType, ActionTypeEntry>;
}

export const TYPE_REGISTRY: TypeRegistry = {
  components: {
    text: { type: 'text', minSdk: '1.0.0', allowsChildren: false, requiresItemTemplate: false },
    image: { type: 'image', minSdk: '1.0.0', allowsChildren: false, requiresItemTemplate: false },
    button: { type: 'button', minSdk: '1.0.0', allowsChildren: false, requiresItemTemplate: false },
    card: { type: 'card', minSdk: '1.0.0', allowsChildren: true, requiresItemTemplate: false },
    column: { type: 'column', minSdk: '1.0.0', allowsChildren: true, requiresItemTemplate: false },
    row: { type: 'row', minSdk: '1.0.0', allowsChildren: true, requiresItemTemplate: false },
    container: {
      type: 'container',
      minSdk: '1.0.0',
      allowsChildren: true,
      requiresItemTemplate: false,
    },
    list: { type: 'list', minSdk: '1.0.0', allowsChildren: false, requiresItemTemplate: true },
    divider: {
      type: 'divider',
      minSdk: '1.0.0',
      allowsChildren: false,
      requiresItemTemplate: false,
    },
    banner: { type: 'banner', minSdk: '1.0.0', allowsChildren: false, requiresItemTemplate: false },
  },
  actions: {
    navigate: { type: 'navigate', minSdk: '1.0.0' },
    external_url: { type: 'external_url', minSdk: '1.0.0' },
    host_action: { type: 'host_action', minSdk: '1.0.0' },
    dismiss: { type: 'dismiss', minSdk: '1.0.0', allowedOnComponents: ['banner'] },
  },
};

export function isKnownComponentType(type: string): type is ComponentType {
  return Object.prototype.hasOwnProperty.call(TYPE_REGISTRY.components, type);
}

export function isKnownActionType(type: string): type is ActionType {
  return Object.prototype.hasOwnProperty.call(TYPE_REGISTRY.actions, type);
}

const SEMVER_RE = /^(\d+)\.(\d+)\.(\d+)$/;

export function parseSemver(version: string): [number, number, number] {
  const match = SEMVER_RE.exec(version);
  if (!match) {
    throw new Error(`Invalid semver string: "${version}"`);
  }
  return [Number(match[1]), Number(match[2]), Number(match[3])];
}

export function compareSemver(a: string, b: string): number {
  const [aMaj, aMin, aPatch] = parseSemver(a);
  const [bMaj, bMin, bPatch] = parseSemver(b);
  if (aMaj !== bMaj) return aMaj - bMaj;
  if (aMin !== bMin) return aMin - bMin;
  return aPatch - bPatch;
}

export function maxSemver(...versions: (string | undefined)[]): string {
  let highest: string | undefined;
  for (const v of versions) {
    if (!v) continue;
    if (!highest || compareSemver(v, highest) > 0) {
      highest = v;
    }
  }
  return highest ?? '1.0.0';
}

/**
 * C-11: Effective minimum SDK is the higher of:
 * - component type minimum SDK
 * - action type minimum SDK (if action is present)
 * - component instance `minSdk` (if present)
 *
 * Returns `null` if the component type or action type is unknown in the registry.
 */
export function getEffectiveMinSdk(
  component: { type: string; minSdk?: string; action?: { type: string } },
  registry: TypeRegistry = TYPE_REGISTRY,
): string | null {
  if (!isKnownComponentType(component.type)) {
    return null;
  }
  const compEntry = registry.components[component.type];

  let actionMinSdk: string | undefined;
  if (component.action !== undefined) {
    if (!isKnownActionType(component.action.type)) {
      return null;
    }
    actionMinSdk = registry.actions[component.action.type].minSdk;
  }

  return maxSemver(compEntry.minSdk, actionMinSdk, component.minSdk);
}

/**
 * C-11: A component is supported on `sdkVersion` iff its type and action type
 * are known and its effective minimum SDK <= `sdkVersion`.
 */
export function isComponentSupported(
  component: { type: string; minSdk?: string; action?: { type: string } },
  sdkVersion: string,
  registry: TypeRegistry = TYPE_REGISTRY,
): boolean {
  const effectiveMin = getEffectiveMinSdk(component, registry);
  if (effectiveMin === null) {
    return false;
  }
  return compareSemver(effectiveMin, sdkVersion) <= 0;
}
