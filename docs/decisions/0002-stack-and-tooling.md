# 0002: Stack and tooling versions

- Status: Accepted
- Date: 2026-12-11
- Affects: all packages

## Context

SPEC §3 fixes the stack (Next.js, NestJS, PostgreSQL, Better Auth, Ajv, Flutter) but not versions or tooling. Several current major releases changed defaults in ways Phase 0 had to handle.

## Decision

| Area | Choice | Why |
|---|---|---|
| Node.js | 24 LTS (`.nvmrc`, `engines >=24`) | LTS, installed locally, supported by every tool below |
| Package manager | pnpm 12, pinned by `packageManager` in `package.json` | SPEC calls for pnpm workspaces; corepack runs the pinned version without a global install |
| Dependency install scripts | Blocked unless listed under `allowBuilds` in `pnpm-workspace.yaml` | pnpm default, which protects against supply-chain attacks. `@parcel/watcher` is denied because it ships prebuilt binaries |
| TypeScript | `~6.0` | TypeScript 7 (the Go rewrite) is not yet supported by typescript-eslint, ts-jest or eslint-config-next (all require < 6.1 or < 7) |
| Module system | ESM (`"type": "module"`) for `contract` and `backend` | NestJS 12 is ESM-only; one module system across packages |
| Backend | NestJS 12, following the official `ts-esm` template | Current major |
| Tests (TypeScript) | Vitest in all three packages | The NestJS 12 template uses Vitest; Jest cannot load ESM-only NestJS without extra configuration |
| Lint | ESLint flat config: shared root config for `contract` and `backend` (ESLint 10, typescript-eslint); `cms` uses eslint-config-next on ESLint 9 | eslint-config-next's plugins do not yet support ESLint 10 |
| Formatting | Prettier for TypeScript, `dart format` for Dart | Checked in CI |
| CMS | Next.js 16 with the App Router, React 19 | Current major |
| PostgreSQL | 18 | 19 is out but only a few months old; 18 has a year of fixes and runs on every managed host. Revisit at deployment (O-10) |
| Flutter | 3.44 (Dart 3.12), iOS deployment target 15.0 | Xcode 27 only builds for iOS 15.0 and later; the template's 13.0 failed to build |

## Consequences

- Run pnpm as `corepack pnpm …` until pnpm is installed (`corepack enable pnpm` or `npm i -g pnpm`).
- Move to TypeScript 7 and ESLint 10 in the CMS once the tooling supports them, recording the change in a new decision.
- Relative imports in ESM packages use `.js` extensions (`import { x } from './x.js'`).
