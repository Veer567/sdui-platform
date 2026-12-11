# 0005: CI security scanning and action pinning

- Status: Accepted
- Date: 2026-12-11
- Affects: `.github/`, SPEC §9. The container part is paused by [0007](0007-defer-docker-checks.md).

## Context

SPEC §9 requires dependency and container scanning in CI. In March 2026 most version tags of `aquasecurity/trivy-action` were force-pushed to malicious code that stole CI secrets (CVE-2026-33634). Mutable tags on third-party actions are therefore a real risk.

## Decision

- Pin every action in workflows to a full commit SHA, with the tag in a comment. Update them by hand.
- **Dependencies:** `pnpm audit --audit-level high` for npm packages, plus Grype (`anchore/scan-action`) over the repository, which reads `pnpm-lock.yaml` and `pubspec.lock`. The build fails on high or critical findings.
- **Container:** CI starts the full Compose stack (`docker compose up --build --wait`), checks `/health`, then scans the built `pulse-backend` image with Grype, failing on high or critical findings. This also checks Phase 0's "Done when" on every push.
- **Updates:** Dependabot was set up and then turned off by the project owner on 2026-12-11 (`.github/dependabot.yml` deleted). Dependencies and actions are updated by hand. Its leftover pull requests (TypeScript 7, ESLint 10, `@types/node` 26, `node:25-alpine`) should be closed without merging: TypeScript 7 and ESLint 10 are not yet supported by the tooling (decision 0002), and `@types/node` 26 and `node:25` do not match the project's Node 24.
- Trivy is not used. If it is adopted later, use only versions listed as safe in advisory GHSA-69fq-xp46-6x23, pinned by SHA.
- GitHub's `dependency-review-action` is not used: it needs GitHub Advanced Security on private repositories.

## Consequences

- A newly disclosed high-severity vulnerability can fail CI with no code change. Fix it by updating the dependency, or by recording a time-limited exception in a decision record. Never lower the threshold (AGENTS rule 10).
- The backend image installs production dependencies only, and its runtime stage is `gcr.io/distroless/nodejs24-debian13:nonroot`. The first scan of a `node:24-alpine` runtime with dev dependencies failed, but its findings were visible only in the job log. After dev dependencies and the bundled npm, corepack and yarn were removed, the remaining findings were three BusyBox CVEs (CVE-2026-38753, -38754, -38755) with no fix available. Distroless has no shell, no BusyBox and no package managers, so it removes them rather than needing an exception.
- The distroless image has no shell, so `docker compose exec backend sh` does not work. Use the logs, or build locally with the `:debug-nonroot` tag, which adds BusyBox, when you need to debug.
- Scan findings appear as annotations on the run and pull request (`.github/scripts/annotate-grype.sh`).
