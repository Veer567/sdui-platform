# 0004: Local object storage image

- Status: Accepted
- Date: 2026-12-11
- Affects: `docker-compose.yml`, SPEC §3 (Media)

## Context

SPEC §3 names MinIO for local S3-compatible storage. Checked on 2026-12-11: MinIO stopped publishing free community Docker images on 23 October 2025, and the community edition repository is in maintenance mode. The last `minio/minio` images on Docker Hub no longer receive security fixes.

## Decision

Use Chainguard's free, maintained MinIO image `cgr.dev/chainguard/minio:latest` for local development only. It runs as non-root user 65532, so the data volume is mounted on `/home/nonroot` to keep that user as the owner.

Production storage remains Cloudflare R2 (SPEC §3). The backend talks to storage only through the S3 API, so the local image can be swapped without code changes.

## Consequences

- SPEC's "MinIO locally" still holds; only the image source changed.
- Chainguard's free tier offers only the `latest` tag, so local MinIO is not version-pinned. This is acceptable for development. If it causes drift, alternatives are Docker's Extended Lifecycle Support MinIO image or another S3-compatible server; record the change in a new decision.
- The image has no shell, so Compose has no MinIO healthcheck. Services that need MinIO (Phase 6) must retry on start.
