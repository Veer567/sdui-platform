# Pulse

Server-driven UI platform for Flutter: build screens in a web CMS, publish them, and the Flutter SDK renders them without a new app release.

**Status:** Milestone 1, Phase 0 (Foundations). The skeleton runs; features start in Phase 1.

## Quick start

Requirements: Docker, Node.js 24, pnpm 12 (`corepack enable pnpm`), Flutter 3.44.

Start PostgreSQL, MinIO and the backend with one command:

```sh
cp .env.example .env && docker compose up --build
```

Then check the backend: `curl http://127.0.0.1:3000/health` returns `{"status":"ok"}`.

| Service | Address |
|---|---|
| Backend API | http://127.0.0.1:3000 |
| PostgreSQL | 127.0.0.1:5432 |
| MinIO API / console | http://127.0.0.1:9000, http://127.0.0.1:9001 |
| CMS (run separately, below) | http://127.0.0.1:3001 |

## Develop

```sh
pnpm install          # TypeScript packages: contract, backend, cms
pnpm --filter @pulse/cms dev        # CMS on port 3001
pnpm --filter @pulse/backend dev    # backend with reload (outside Docker)

pnpm lint && pnpm typecheck && pnpm test   # what CI runs for TypeScript
```

Flutter:

```sh
cd apps/campus_events && flutter run       # demo app, uses sdk/pulse_flutter by path
cd sdk/pulse_flutter && flutter analyze && flutter test
```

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
