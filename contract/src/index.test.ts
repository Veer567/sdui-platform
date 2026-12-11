import { describe, expect, it } from 'vitest';
import { CONTRACT_PACKAGE_NAME } from './index.js';

describe('contract package', () => {
  it('is importable', () => {
    expect(CONTRACT_PACKAGE_NAME).toBe('@pulse/contract');
  });
});
