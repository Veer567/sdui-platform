# 0010: Update-required SDK response shape

- Status: Accepted
- Date: 2026-12-16
- Affects: `backend/src/sdk-delivery/`, `sdk/pulse_flutter/` (Phase 4)
- Related rules: B-8, B-9, C-11, docs/decisions/0001

## Context

`docs/decisions/0001` deferred the exact HTTP status and body for the `update-required` response to Phase 3. When `GET /v1/sdk/screens/{screenId}` filters a screen for the client's `X-Pulse-SDK-Version` (B-9), the root component (or a `list`'s `itemTemplate`) may be unsupported and have no `fallback`.

## Decision

When a screen cannot be served safely for the requesting `X-Pulse-SDK-Version`, `GET /v1/sdk/screens/{screenId}` responds with HTTP **`426 Upgrade Required`** and the JSON body:

```json
{
  "code": "UPDATE_REQUIRED",
  "screenId": "home",
  "minSdk": "1.2.0",
  "clientSdk": "1.0.0",
  "message": "Screen \"home\" requires SDK >= 1.2.0."
}
```

## Consequences

- `426 Upgrade Required` is unambiguously distinct from `404 Not Found` and `5xx` errors.
- Phase 4's SDK networking layer can detect `426` / `code: "UPDATE_REQUIRED"`, keep the last-known-good cached screen, and emit a diagnostic with `minSdk` and `clientSdk`.
