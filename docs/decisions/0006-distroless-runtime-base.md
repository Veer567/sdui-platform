# 0006: Distroless runtime base

- Status: Superseded by [0007](0007-defer-docker-checks.md). Debian 12 shipped Node 24.14.0 and libc6 with fixable high-severity CVEs, so the runtime returned to Debian 13.
- Date: 2026-12-11
- Affects: `backend/Dockerfile`, CI image scan

## Context

The CI image scan found high-severity vulnerabilities in Debian 13 runtime packages, including `libc6` and `libstdc++6`, with no fixed versions reported. The compose smoke test passed, so the failure was isolated to the distroless runtime base.

## Decision

Use the Node 24 Debian 12 distroless nonroot image for the backend runtime. Keep Grype's existing high-severity failure threshold and scan the complete runtime image.

## Consequences

The runtime remains Node 24, nonroot and shell-free. CI continues to report vulnerabilities in the selected runtime base and fails on high or critical findings.
