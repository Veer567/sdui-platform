# 0005: CI security scanning and action pinning

- Status: Accepted
- Date: 2026-12-11
- Affects: `.github/`, SPEC §9

## Context

SPEC §9 requires dependency and container scanning in CI. In March 2026 most version tags of `aquasecurity/trivy-action` were force-pushed to malicious code that stole CI secrets (CVE-2026-33634). Mutable tags on third-party actions are therefore a real risk.

## Decision

- Pin every action in workflows to a full commit SHA, with the tag in a comment. Dependabot (`github-actions` ecosystem) proposes updates.
- **Dependencies:** `pnpm audit --audit-level high` for npm packages, plus Grype (`anchore/scan-action`) over the repository, which reads `pnpm-lock.yaml` and `pubspec.lock`. The build fails on high or critical findings.
- **Container:** CI starts the full Compose stack (`docker compose up --build --wait`), checks `/health`, then scans the built `pulse-backend` image with Grype, failing on high or critical findings. This also checks Phase 0's "Done when" on every push.
- **Updates:** Dependabot weekly for npm, pub, Docker, Docker Compose and GitHub Actions.
- Trivy is not used. If it is adopted later, use only versions listed as safe in advisory GHSA-69fq-xp46-6x23, pinned by SHA.
- GitHub's `dependency-review-action` is not used: it needs GitHub Advanced Security on private repositories.

## Consequences

- A newly disclosed high-severity vulnerability can fail CI with no code change. Fix it by updating the dependency, or by recording a time-limited exception in a decision record. Never lower the threshold (AGENTS rule 10).
- The backend image installs production dependencies only and removes npm, corepack and yarn from the runtime stage, which the app never uses.
