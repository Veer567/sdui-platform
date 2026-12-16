import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { validateTokenSet } from '../token-validator.js';
import { validateScreen } from '../validator.js';

const fixturesDir = fileURLToPath(new URL('../../fixtures', import.meta.url));
const validDir = join(fixturesDir, 'valid');
const invalidDir = join(fixturesDir, 'invalid');
const tokensDir = join(fixturesDir, 'tokens');

const validFiles = readdirSync(validDir)
  .filter((f) => f.endsWith('.json'))
  .sort();
const invalidFiles = readdirSync(invalidDir)
  .filter((f) => f.endsWith('.json'))
  .sort();

describe('Contract screen validator (C-1 to C-13)', () => {
  it('has at least 15 valid and 15 invalid fixtures', () => {
    expect(validFiles.length).toBeGreaterThanOrEqual(15);
    expect(invalidFiles.length).toBeGreaterThanOrEqual(15);
  });

  it.each(validFiles)('accepts valid fixture: %s', (file) => {
    const raw = readFileSync(join(validDir, file), 'utf8');
    const result = validateScreen(raw);
    expect(result.issues).toEqual([]);
    expect(result.valid).toBe(true);
    expect(result.hasFatalIssues).toBe(false);
  });

  it.each(invalidFiles)('rejects invalid fixture: %s', (file) => {
    const raw = readFileSync(join(invalidDir, file), 'utf8');
    const result = validateScreen(raw);
    expect(result.valid).toBe(false);
    expect(result.issues.length).toBeGreaterThan(0);
  });

  it('classifies unknown component and action types as non-fatal (C-12)', () => {
    const unknownComp = validateScreen(
      readFileSync(join(invalidDir, 'c3-unknown-component-type.json'), 'utf8'),
    );
    expect(unknownComp.valid).toBe(false);
    expect(unknownComp.hasFatalIssues).toBe(false);
    expect(unknownComp.issues[0]?.severity).toBe('non_fatal');
    expect(unknownComp.issues[0]?.componentId).toBe('future-countdown');
    expect(unknownComp.issues[0]?.field).toBe('type');

    const unknownAction = validateScreen(
      readFileSync(join(invalidDir, 'c4-unknown-action-type.json'), 'utf8'),
    );
    expect(unknownAction.valid).toBe(false);
    expect(unknownAction.hasFatalIssues).toBe(false);
    expect(unknownAction.issues[0]?.severity).toBe('non_fatal');
    expect(unknownAction.issues[0]?.componentId).toBe('share-btn');
    expect(unknownAction.issues[0]?.field).toBe('action.type');
  });

  it('identifies componentId and field in fatal errors (CMS-7)', () => {
    const dup = validateScreen(
      readFileSync(join(invalidDir, 'c2-duplicate-id-in-fallback.json'), 'utf8'),
    );
    expect(dup.hasFatalIssues).toBe(true);
    expect(dup.issues.some((i) => i.componentId === 'primary-btn' && i.field === 'id')).toBe(true);

    const badUrl = validateScreen(
      readFileSync(join(invalidDir, 'c4-disallowed-url-scheme-javascript.json'), 'utf8'),
    );
    expect(badUrl.hasFatalIssues).toBe(true);
    expect(badUrl.issues.some((i) => i.componentId === 'xss-btn' && i.field === 'action.url')).toBe(
      true,
    );
  });

  it('validates light and dark token fixtures', () => {
    const light = JSON.parse(readFileSync(join(tokensDir, 'light.json'), 'utf8')) as unknown;
    const dark = JSON.parse(readFileSync(join(tokensDir, 'dark.json'), 'utf8')) as unknown;
    expect(validateTokenSet(light).valid).toBe(true);
    expect(validateTokenSet(dark).valid).toBe(true);
    expect(validateTokenSet({ colors: {}, typography: {} }).valid).toBe(false);
  });
});
