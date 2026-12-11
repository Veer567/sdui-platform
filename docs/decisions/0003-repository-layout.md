# 0003: Repository layout and root files

- Status: Accepted
- Date: 2026-12-11
- Affects: whole repository, `AGENTS.md` §2

## Context

SPEC §3 gives the top-level folders. Phase 0 also needs root-level files (workspace, tooling and Compose configuration) that no agent owns in `AGENTS.md` §2.

## Decision

```
package.json, pnpm-workspace.yaml, pnpm-lock.yaml   pnpm workspace: contract, backend, cms
tsconfig.base.json, eslint.config.mjs               shared TypeScript and lint config
.prettierrc.json, .editorconfig, .nvmrc             formatting and Node version
docker-compose.yml, .dockerignore, .env.example     local stack (docker/ holds extra config)
.github/workflows/ci.yml, .github/dependabot.yml    CI and dependency updates
contract/        @pulse/contract (TypeScript, ESM)
backend/         @pulse/backend (NestJS) + Dockerfile
cms/             @pulse/cms (Next.js)
sdk/pulse_flutter/   Flutter package
sdk/preview_web/     Flutter Web preview (Phase 5)
apps/campus_events/  Flutter demo app, depends on the SDK by path
docker/          extra container configuration
docs/            SPEC, plan, requirements, decisions, devlog, reference
```

- `docker-compose.yml` sits at the root so `docker compose up` works from a fresh clone. The Backend agent owns it, along with the other root tooling files listed above.
- Flutter packages are not pnpm workspace members. The app uses the SDK through a path dependency rather than a pub workspace, which keeps each Flutter project self-contained.
- `pubspec.lock` is committed for the app and not for the SDK package, following Dart guidance.
- Local ports: backend 3000, CMS 3001, PostgreSQL 5432, MinIO 9000 (API) and 9001 (console), all bound to 127.0.0.1.

## Consequences

`AGENTS.md` §2 now lists root tooling files under the Backend agent.
