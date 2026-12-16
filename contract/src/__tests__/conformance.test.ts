import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { validateScreen } from '../validator.js';

const contractRoot = fileURLToPath(new URL('../..', import.meta.url));
const validDir = join(contractRoot, 'fixtures/valid');
const invalidDir = join(contractRoot, 'fixtures/invalid');
const dartDir = join(contractRoot, 'dart');

function hasDartCli(): boolean {
  try {
    execFileSync('dart', ['--version'], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}

interface DartFixtureResult {
  file: string;
  valid: boolean;
  hasFatalIssues: boolean;
}

describe('Cross-language TS vs Dart conformance (C-10)', () => {
  const dartAvailable = hasDartCli();

  it.skipIf(!dartAvailable)(
    'TypeScript and Dart validators agree on every valid and invalid fixture',
    () => {
      const files = [
        ...readdirSync(validDir)
          .filter((f) => f.endsWith('.json'))
          .sort()
          .map((f) => join(validDir, f)),
        ...readdirSync(invalidDir)
          .filter((f) => f.endsWith('.json'))
          .sort()
          .map((f) => join(invalidDir, f)),
      ];

      const stdout = execFileSync('dart', ['run', 'bin/validate_fixtures.dart', ...files], {
        cwd: dartDir,
        encoding: 'utf8',
        maxBuffer: 10 * 1024 * 1024,
      });

      const dartResults = JSON.parse(stdout) as DartFixtureResult[];
      expect(dartResults).toHaveLength(files.length);

      for (const dartRes of dartResults) {
        const raw = readFileSync(dartRes.file, 'utf8');
        const tsRes = validateScreen(raw);
        expect({
          file: dartRes.file,
          valid: dartRes.valid,
          hasFatalIssues: dartRes.hasFatalIssues,
        }).toEqual({
          file: dartRes.file,
          valid: tsRes.valid,
          hasFatalIssues: tsRes.hasFatalIssues,
        });
      }
    },
  );
});
