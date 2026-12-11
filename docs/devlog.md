# Devlog

## 2026-12-11: Planning documents added

- Added the specification, requirements, Milestone 1 plan, agent guide and demo to the repository.
- Resolved 25 contradictions between them; see [decision 0001](decisions/0001-reconcile-planning-documents.md). The main changes: releases are created in Development and promoted unchanged to Production; Production actions are Admin only in M1; the Dart validator must match the TypeScript validator on every fixture; directory ownership was fixed for every agent.
- Set up the branching workflow: `main` holds the stable version; all work happens on `phase/*`, `feat/*`, `fix/*`, `docs/*` or `chore/*` branches and is merged after review (AGENTS.md section 3).
- Next: Phase 0 (Foundations) on branch `phase/0-foundations`.

## 2026-12-11: Phase 0, Foundations

- Scaffolded the pnpm workspace (`contract`, `backend`, `cms`), the NestJS backend with `GET /health`, the Next.js CMS placeholder, the Flutter SDK package and the `campus_events` app.
- `docker-compose.yml` runs PostgreSQL 18, MinIO and the backend. MinIO comes from Chainguard's image because MinIO stopped publishing community images ([0004](decisions/0004-local-object-storage.md)).
- CI: lint, typecheck, tests and builds for TypeScript; format, analyze and tests for Flutter; a Compose smoke test that calls `/health`; Grype dependency and image scans. Actions are pinned to commit SHAs after the 2026 trivy-action compromise ([0005](decisions/0005-ci-security-scanning.md)).
- Surprises: NestJS 12 is ESM-only, so the backend uses Vitest, not Jest. TypeScript 7 is not yet supported by the lint and test tooling, so it stays on 6.0. The CMS stays on ESLint 9 for eslint-config-next. Xcode 27 needs iOS 15 as the minimum target ([0002](decisions/0002-stack-and-tooling.md)).
- Verified locally: lint, typecheck, tests and builds pass; the built backend answers `/health`; the CMS serves its page; the app builds for the iOS simulator. Not verified locally: `docker compose up`, because Docker is not installed on this machine. CI runs it on every push.
- Next: Phase 1 (Contract) on `phase/1-contract`, after Phase 0 passes review and is merged.

## 2026-12-11: CI fixed, Docker checks paused

- The Docker image scan never passed: every base image (Alpine, distroless Debian 13 and 12) has high-severity CVEs, most with no fix yet. A Copilot change to Debian 12 (decision 0006) added fixable Node and libc CVEs, so the runtime is back on Debian 13.
- The project owner paused Docker until Phase 3 ([0007](decisions/0007-defer-docker-checks.md)). The Compose smoke test and image scan now run only when started by hand; all other CI checks run on every push.
- Dependabot was turned off (`dependabot.yml` deleted). Its open PRs (TypeScript 7, ESLint 10, `@types/node` 26, `node:25-alpine`) should be closed: TypeScript 7 and ESLint 10 are not yet supported by the tooling ([0002](decisions/0002-stack-and-tooling.md)), and `@types/node` 26 and `node:25` do not match the project's Node 24.
- README now starts without Docker.
