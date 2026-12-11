# Pulse

Server-driven UI platform for Flutter: build screens in a web CMS, publish them, and the Flutter SDK renders them without a new app release.

**Status:** Milestone 1, Phase 0 (Foundations) done. Next: Phase 1 (Contract).

## Quick start

Requirements now: **Node.js 24**, **pnpm 12** and **Flutter 3.44**. Docker is not needed until Phase 3 (see below).

```sh
git clone https://github.com/Veer567/sdui-platform.git && cd sdui-platform
corepack enable pnpm        # or: npm install -g pnpm
pnpm install                # TypeScript packages: contract, backend, cms

pnpm lint && pnpm typecheck && pnpm test   # the same checks CI runs
```

Run things:

```sh
pnpm --filter @pulse/backend dev   # backend on http://127.0.0.1:3000, try /health
pnpm --filter @pulse/cms dev       # CMS on http://127.0.0.1:3001

cd apps/campus_events && flutter pub get && flutter run   # demo app (uses sdk/pulse_flutter)
cd sdk/pulse_flutter && flutter pub get && flutter test   # SDK tests
```

## Docker (from Phase 3)

The database (PostgreSQL) and file storage (MinIO) run in Docker. Nothing uses them before Phase 3, so Docker is optional until then ([decision 0007](docs/decisions/0007-defer-docker-checks.md)). Once Docker is installed:

```sh
cp .env.example .env && docker compose up --build
curl http://127.0.0.1:3000/health   # {"status":"ok"}
```

| Service | Address |
|---|---|
| Backend API | http://127.0.0.1:3000 |
| PostgreSQL | 127.0.0.1:5432 |
| MinIO API / console | http://127.0.0.1:9000, http://127.0.0.1:9001 |

## Repository

| Path | What |
|---|---|
| `contract/` | Screen contract: JSON Schemas, fixtures, validator |
| `backend/` | NestJS API |
| `cms/` | Next.js CMS |
| `sdk/pulse_flutter/` | Flutter SDK |
| `sdk/preview_web/` | Flutter Web build for the CMS preview (Phase 5) |
| `apps/campus_events/` | Demo host app |
| `docker/` | Extra local container configuration |
| `docs/` | Specification, plan, decisions, devlog |

## Documentation

- [docs/SPEC.md](docs/SPEC.md): build specification, the source of truth
- [AGENTS.md](AGENTS.md): who builds what, in which order, and the git workflow
- [docs/](docs/README.md): implementation plan, requirements, decisions and devlog
- [docs/demo.html](docs/demo.html): interactive demo of the idea (download and open in a browser)

## Branching

`main` always holds the stable version. New work goes on a branch created from `main` (`phase/<n>-<name>`, `feat/…`, `fix/…`, `docs/…`, `chore/…`) and is merged back through a pull request once it works and is reviewed. Stable points are tagged `m1-phase-<n>`. Details: [AGENTS.md section 3](AGENTS.md#3-git-workflow).
