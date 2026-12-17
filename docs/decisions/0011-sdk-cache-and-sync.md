# 0011: SDK cache eviction, size limit, and update interval

- Status: Accepted
- Date: 2026-12-16
- Affects: `sdk/pulse_flutter/lib/src/cache/`, `sdk/pulse_flutter/lib/src/sync/`
- Related rules: SDK-3, SDK-4, SDK-5, SDK-7, SDK-8, SDK-10, O-07

## Context

`docs/decisions/0001` and `AGENTS.md` Phase 4 require a decision record for open item `O-07`: cache eviction policy, size limit, and periodic update interval.

## Decision

1. **Storage backends (`SDK-7`):**
   - Mobile uses `SqlitePulseCache`: SQLite (`sqflite`) stores manifest metadata, screen index/checksums/eviction metadata, and dismissed banners (`pulse_manifest`, `pulse_screens`, `pulse_dismissed_banners`), while `FilesystemScreenStore` persists screen payloads atomically on the filesystem (`screens/`).
   - Flutter Web (and local-only mode) uses `MemoryPulseCache` behind the same `PulseCache` interface.
2. **Size limit & eviction:**
   - Default `maxCacheBytes` is **10 MB** (`10 * 1024 * 1024` bytes) across cached screens.
   - When a newly cached screen pushes total cached screen bytes above `maxCacheBytes`, the least-recently-accessed (`last_accessed_at ASC`) screens are evicted until total size fits within the limit (protecting the newly inserted screen if it is the sole entry).
3. **Periodic update interval (`SDK-3`):**
   - Default `updateInterval` is **5 minutes** (`Duration(minutes: 5)`), configurable via `PulseConfig.updateInterval`.
   - Sync also triggers at launch (`Pulse.init`) and on return to foreground (`WidgetsBindingObserver` `AppLifecycleState.resumed`), using `ETag` / `If-None-Match` so unchanged manifests return `304 Not Modified`.

## Consequences

- Bounds on-device storage while keeping recently viewed screens available offline (`SDK-8`).
- Periodic 5-minute ETag checks are lightweight and ensure rollbacks (`SDK-5`) reach active devices promptly.
