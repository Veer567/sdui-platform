# 0007: Pause Docker checks in CI until Phase 3

- Status: Accepted (decided by the project owner)
- Date: 2026-12-11
- Affects: `.github/workflows/`, SPEC §9 (container scanning), decisions 0005 and 0006

## Context

The Phase 0 Compose smoke test passed in CI: PostgreSQL, MinIO and the backend started and `/health` answered. The backend image scan never passed. Every runtime base tried has high-severity findings, most with no fix released yet:

| Base | Findings |
|---|---|
| `node:24-alpine` | BusyBox CVE-2026-38753/54/55, no fix |
| distroless `nodejs24-debian13` | libc6 CVE-2026-146837/38 and gcc runtime libraries CVE-2026-95619 and CVE-2026-102010, no fix |
| distroless `nodejs24-debian12` (decision 0006) | the above gcc CVE, plus Node 24.14.0 and libc6 CVEs that *do* have fixes |

Nothing in Phase 0 or Phase 1 runs in Docker, and the development machine cannot install Docker yet.

## Decision

- Move the Compose smoke test and image scan out of the `CI` workflow into `.github/workflows/docker.yml`, which runs only when started by hand.
- The `CI` workflow keeps everything else: TypeScript lint, type-check, tests and build; Flutter format, analyze and tests; and the dependency scan (`pnpm audit` and Grype over the lockfiles).
- Return the runtime image to distroless Debian 13 (replacing decision 0006). Its remaining findings have no fix, while Debian 12 adds fixable ones.
- The threshold is not lowered: when the Docker workflow runs, it still fails on high or critical findings.

## Resume before Phase 3

Phase 3 (Backend core) needs PostgreSQL, so before it starts:

1. Switch `docker.yml` back to running on every push.
2. Decide how the image scan handles CVEs with no fix. Options: a Chainguard Node runtime image (minimal, often scans clean, but the free tier offers only the newest Node); failing only on findings that have a fix; or a time-limited, documented ignore list. Record the choice in a new decision.

## Consequences

- SPEC §9's "container scanning in CI from Phase 0" is paused until Phase 3. Dependency scanning still runs on every push.
- The Phase 0 "Done when" item "`docker compose up` starts PostgreSQL, MinIO and the health endpoint" was met in CI on 2026-12-11, before the pause.
