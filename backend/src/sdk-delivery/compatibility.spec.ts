import { describe, expect, it } from 'vitest';
import type { Screen } from '@pulse/contract';
import { filterScreenForSdk } from './compatibility.js';

describe('filterScreenForSdk (B-9, C-11)', () => {
  it('substitutes fallback when child minSdk exceeds client SDK version', () => {
    const screen: Screen = {
      schemaVersion: 1,
      screenId: 'home',
      root: {
        id: 'col',
        type: 'column',
        children: [
          {
            id: 'future-btn',
            type: 'button',
            minSdk: '1.2.0',
            props: { label: 'New' },
            fallback: {
              id: 'legacy-text',
              type: 'text',
              props: { value: 'Update app' },
            },
          },
        ],
      },
    };

    const older = filterScreenForSdk(screen, '1.0.0');
    expect(older.status).toBe('ok');
    if (older.status === 'ok') {
      expect(older.screen.root.children).toHaveLength(1);
      expect(older.screen.root.children?.[0]?.id).toBe('legacy-text');
    }

    const newer = filterScreenForSdk(screen, '1.2.0');
    expect(newer.status).toBe('ok');
    if (newer.status === 'ok') {
      expect(newer.screen.root.children?.[0]?.id).toBe('future-btn');
    }
  });

  it('returns update_required when root is unsupported and has no fallback', () => {
    const screen: Screen = {
      schemaVersion: 1,
      screenId: 'home',
      root: {
        id: 'root-btn',
        type: 'button',
        minSdk: '2.0.0',
        props: { label: 'Future' },
      },
    };

    const res = filterScreenForSdk(screen, '1.0.0');
    expect(res).toEqual({ status: 'update_required', minSdk: '2.0.0' });
  });
});
