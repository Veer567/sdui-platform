import {
  getEffectiveMinSdk,
  isComponentSupported,
  type Component,
  type Screen,
} from '@pulse/contract';

export type FilterOutcome =
  { status: 'ok'; screen: Screen } | { status: 'update_required'; minSdk: string };

function filterComponent(component: Component, sdkVersion: string): Component | null {
  if (!isComponentSupported(component, sdkVersion)) {
    if (component.fallback) {
      return filterComponent(component.fallback, sdkVersion);
    }
    return null;
  }

  const next: Component = {
    ...component,
  };

  if (component.children) {
    const filteredChildren: Component[] = [];
    for (const child of component.children) {
      const filtered = filterComponent(child, sdkVersion);
      if (filtered !== null) {
        filteredChildren.push(filtered);
      }
    }
    next.children = filteredChildren;
  }

  if (component.itemTemplate) {
    const filteredTemplate = filterComponent(component.itemTemplate, sdkVersion);
    if (filteredTemplate === null) {
      // A list without a renderable itemTemplate cannot be served safely;
      // fall back if the list itself has a fallback.
      if (component.fallback) {
        return filterComponent(component.fallback, sdkVersion);
      }
      return null;
    }
    next.itemTemplate = filteredTemplate;
  }

  if (component.fallback) {
    const filteredFallback = filterComponent(component.fallback, sdkVersion);
    if (filteredFallback !== null) {
      next.fallback = filteredFallback;
    } else {
      delete next.fallback;
    }
  }

  return next;
}

/**
 * B-9 / C-11: Filters a screen tree for `sdkVersion`, substituting `fallback`
 * where available and returning `update_required` if the root cannot be served safely.
 */
export function filterScreenForSdk(screen: Screen, sdkVersion: string): FilterOutcome {
  const filteredRoot = filterComponent(screen.root, sdkVersion);
  if (filteredRoot === null) {
    return {
      status: 'update_required',
      minSdk: getEffectiveMinSdk(screen.root) ?? '1.0.0',
    };
  }
  return {
    status: 'ok',
    screen: {
      ...screen,
      root: filteredRoot,
    },
  };
}
