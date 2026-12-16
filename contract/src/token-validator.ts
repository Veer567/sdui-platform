import { readFileSync } from 'node:fs';
import Ajv, { type ValidateFunction } from 'ajv';
import type { ValidationIssue } from './types.js';

function createTokenSetValidator(): ValidateFunction {
  const url = new URL('../schemas/tokens.schema.json', import.meta.url);
  const schema = JSON.parse(readFileSync(url, 'utf8')) as Record<string, unknown>;
  const AjvConstructor = Ajv as unknown as new (opts?: Record<string, unknown>) => {
    compile: (s: Record<string, unknown>) => ValidateFunction;
  };
  const ajv = new AjvConstructor({ allErrors: true, strict: false });
  return ajv.compile(schema);
}

const validateTokensSchema = createTokenSetValidator();

export interface TokenValidationResult {
  valid: boolean;
  issues: ValidationIssue[];
}

export function validateTokenSet(input: unknown): TokenValidationResult {
  const ok = validateTokensSchema(input);
  if (ok) {
    return { valid: true, issues: [] };
  }
  const issues: ValidationIssue[] = (validateTokensSchema.errors ?? []).map((err) => ({
    code: 'TOKEN_SCHEMA_ERROR',
    message: `Token set at ${err.instancePath || '/'}: ${err.message ?? 'invalid'}.`,
    severity: 'fatal',
    path: err.instancePath || '/',
  }));
  return { valid: false, issues };
}
