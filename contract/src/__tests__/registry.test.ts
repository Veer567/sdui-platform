import { describe, expect, it } from 'vitest';
import {
  TYPE_REGISTRY,
  compareSemver,
  getEffectiveMinSdk,
  isComponentSupported,
} from '../registry.js';

describe('TYPE_REGISTRY and effective minSdk (C-11)', () => {
  it('contains all 10 M1 component types and 4 M1 action types', () => {
    expect(Object.keys(TYPE_REGISTRY.components).sort()).toEqual([
      'banner',
      'button',
      'card',
      'column',
      'container',
      'divider',
      'image',
      'list',
      'row',
      'text',
    ]);
    expect(Object.keys(TYPE_REGISTRY.actions).sort()).toEqual([
      'dismiss',
      'external_url',
      'host_action',
      'navigate',
    ]);
  });

  it('compares semver versions accurately', () => {
    expect(compareSemver('1.0.0', '1.0.0')).toBe(0);
    expect(compareSemver('1.2.0', '1.1.9')).toBeGreaterThan(0);
    expect(compareSemver('1.0.1', '1.1.0')).toBeLessThan(0);
    expect(compareSemver('2.0.0', '1.99.99')).toBeGreaterThan(0);
  });

  it('computes effective minSdk as max of type, action, and instance minSdk', () => {
    expect(getEffectiveMinSdk({ type: 'text' })).toBe('1.0.0');
    expect(getEffectiveMinSdk({ type: 'button', minSdk: '1.2.0' })).toBe('1.2.0');
    expect(
      getEffectiveMinSdk({
        type: 'button',
        minSdk: '1.1.0',
        action: { type: 'navigate' },
      }),
    ).toBe('1.1.0');
  });

  it('returns null / unsupported for unknown component or action types', () => {
    expect(getEffectiveMinSdk({ type: 'countdown' })).toBeNull();
    expect(getEffectiveMinSdk({ type: 'button', action: { type: 'share' } })).toBeNull();
    expect(isComponentSupported({ type: 'countdown' }, '9.9.9')).toBe(false);
    expect(isComponentSupported({ type: 'button', action: { type: 'share' } }, '9.9.9')).toBe(
      false,
    );
    expect(isComponentSupported({ type: 'button', minSdk: '1.2.0' }, '1.1.0')).toBe(false);
    expect(isComponentSupported({ type: 'button', minSdk: '1.2.0' }, '1.2.0')).toBe(true);
  });
});
