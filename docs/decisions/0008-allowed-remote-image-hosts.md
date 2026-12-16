# 0008: Allowed remote image hosts

- Status: Accepted
- Date: 2026-12-16
- Affects: `contract/schemas/components/image.schema.json`, `contract/src/validator.ts`, `contract/dart/lib/src/validator.dart`
- Related rules: C-4, C-9, M-2

## Context

`docs/decisions/0001` left open the policy for allowed hosts on remote image URLs (`image.props.url`). In Milestone 1, images are served from MinIO in local development (`http://localhost:9000/...`), Cloudflare R2 or a CDN in deployment (M-2), and example/test URLs in contract fixtures.

## Decision

1. **Contract schema & validator level:** `image.props.url` MUST be a valid `http://` or `https://` URL (matching `external_url` scheme restrictions in C-4 and preventing `javascript:`, `data:`, or `file:` URIs per C-9). The static JSON Schema does **not** hardcode a single production CDN hostname so that local MinIO, deployed R2/CDN origins, and portable fixtures all validate consistently across environments.
2. **Environment/runtime enforcement:** Host allowlisting (restricting image URLs to the configured media CDN / MinIO / R2 origin) is enforced at runtime via environment configuration in the Backend media/publish pipeline (Phase 3/6) and optional SDK configuration, rather than baked into the shared JSON Schema.

## Consequences

- Contract fixtures remain portable across local, CI, and deployed environments.
- Disallowed URL schemes (`data:`, `javascript:`, `file:`, `ftp:`) are rejected everywhere at contract validation time.
- Production deployments can enforce strict origin allowlists without changing `schemaVersion: 1`.
