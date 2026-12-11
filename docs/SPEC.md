# Pulse: Build Specification (Milestone 1)

Version 1.1 (reconciled, 2026-12-11). Changes from 1.0 are recorded in [decisions/0001](decisions/0001-reconcile-planning-documents.md).

Source of truth for every agent working in this repository. If this file and any other source disagree, this file wins. Rules use MUST, MUST NOT and MAY. Each rule has an ID; reference IDs in commits and decision records.

## 0. How to use this document

- Precedence: `docs/SPEC.md` > `AGENTS.md` > `docs/implementation-plan-m1.md` > `docs/requirements-v1.1.md`. `docs/demo.html` is illustrative, not normative.
- Build only what is listed under Milestone 1 (section 2). Anything else is out of scope even if it seems useful.
- Work one phase at a time, in the order in `AGENTS.md`. Do not start a phase until the previous phase's "Done when" is true. Phases do not overlap.
- If a rule is ambiguous or missing, write a short decision record in `docs/decisions/` and continue with the most conservative choice. Do not invent product behaviour silently.

## 1. Product

Pulse is a server-driven UI platform for Flutter. Teams build screens in a web CMS; the backend validates, versions and delivers them; the Flutter SDK validates, caches and renders them. Pulse controls presentation; the host app controls business logic, navigation, authentication and domain data (P-1).

## 2. Milestone 1 scope

**In:** shared contract and validator; Flutter SDK (render, actions, data providers, cache, compatibility); NestJS backend; Next.js CMS (JSON editor, basic visual editor, Flutter Web preview); drafts, immutable versions, releases, rollback; Development and Production environments; roles Admin and Editor; image upload and optimization; screen view and click analytics; Docker Compose; demo host app `campus_events`.

**Out (do not build):** Staging, invitations, multiple organizations, extra roles, approval workflow, A/B tests, drag and drop, templates, billing, quotas, onboarding flow, Dialog component, video, localization beyond one default locale, native Android/iOS SDKs, operational analytics (latency, cache hit rate), dark-mode token sets, CMS contrast checks.

## 3. Stack and layout

| Layer | Choice |
|---|---|
| CMS | Next.js, TypeScript |
| Backend | NestJS, TypeScript, feature-based modular monolith |
| Database | PostgreSQL |
| Auth | Better Auth |
| Contract | JSON Schema validated with Ajv; one shared package |
| SDK | Flutter and Dart; SQLite (sqflite) cache on mobile |
| Media | S3-compatible storage: MinIO locally, Cloudflare R2 deployed |
| Local run | Docker Compose |

```
contract/  backend/  cms/  sdk/pulse_flutter/  sdk/preview_web/
apps/campus_events/  docker/  .github/workflows/
docs/SPEC.md  docs/decisions/  docs/devlog.md  docs/reference/
```

## 4. Contract

- **C-1** A screen is `{ schemaVersion, screenId, root }`. `root` is a component tree. No other top-level fields.
- **C-2** Every component has `id`, `type`, optional `props`, optional `children` (only where allowed), optional `action`, optional `minSdk`, optional `fallback` (a component). `list` also has `itemTemplate` (a component). Every component MUST have an `id`, including components inside `fallback` and `itemTemplate`. IDs MUST be unique within a screen.
- **C-3** M1 component types: `text`, `image`, `button`, `card`, `column`, `row`, `container`, `list`, `divider`, `banner`.
- **C-4** Actions: `navigate {screenId, params?}`, `external_url {url}` (http and https only), `host_action {name, params?}`, `dismiss` (banners only). A banner with `props.dismissible: true` shows a close control that performs `dismiss`. `dismiss` MAY also be the banner's own `action`. It is invalid on any other component.
- **C-5** `list` renders either static `props.items` (an array of flat key-value objects) or `props.provider` (a host data provider name), never both, through its `itemTemplate`. `props.emptyText` is shown when there are no items. Bindings are plain lookups written `{{item.field}}`. No expressions, no logic.
- **C-6** Colours, typography and spacing are referenced by design token name (`color.primary`, `space.md`). Literals only where the schema allows.
- **C-7** Limits: payload 256 KB, nesting depth 12, 300 components. Validators MUST enforce them.
- **C-8** Text fields accept a plain string. The schema MUST also accept a map of locale code to string, reserved for Milestone 2. The M1 CMS writes plain strings only. An M1 SDK that receives a map renders the entry for the exact device locale, then the device language, then the first entry, and reports a diagnostic.
- **C-9** No scripts, expressions or executable content anywhere.
- **C-10** The TypeScript validator and the Dart parser MUST reach the same verdict (valid or invalid) on every fixture in `contract/fixtures` (at least 15 valid, 15 invalid; each invalid file is named for the rule it breaks). The Dart side therefore implements the full rules, not only depth, count and required fields.
- **C-11** The contract package holds a type registry giving the SDK version that introduced each component and action type. A component's effective minimum SDK is the higher of its type minimum and its own `minSdk`. A component whose action type is unsupported is itself unsupported.
- **C-12** Issue severity: structural errors (bad envelope, missing `id` or `type`, bad action parameters, disallowed URL scheme, limits exceeded) are fatal: the screen is rejected. Unknown component or action types are non-fatal on the device: the SDK skips the component or uses its fallback (SDK-6). Both still make a fixture invalid under C-10.
- **C-13** `screenId` is the screen's slug, unique within an application. `navigate.screenId` and the SDK screen endpoint use it. The backend MUST reject a draft whose `screenId` differs from its screen's slug.

Illustrative example:

```json
{ "schemaVersion": 1, "screenId": "home",
  "root": { "id": "root", "type": "column", "children": [
    { "id": "fest", "type": "banner", "props": { "title": "Tech Fest 2027", "dismissible": true },
      "action": { "type": "navigate", "screenId": "tech-fest" } },
    { "id": "today", "type": "list", "props": { "provider": "todays_events", "emptyText": "No events today" },
      "itemTemplate": { "id": "event-card", "type": "card", "children": [
        { "id": "event-title", "type": "text", "props": { "value": "{{item.title}}" } } ] } } ] } }
```

## 5. Flutter SDK

- **SDK-1** Public API: `Pulse.init(config)`, `PulseScreen(screenId:)`, registration of a navigation callback, host actions, data providers, loading and error builders, and a diagnostics callback. `config` includes the SDK key, an optional list of screen IDs to prefetch, and the two analytics switches from SDK-11.
- **SDK-2** The SDK MUST NOT push routes. Navigate calls the host navigation callback with the screen ID.
- **SDK-3** Fetch the manifest first, then screens on demand, plus any prefetch screens listed in `config`. Use ETags. Check for updates at launch, on return to foreground and periodically. The periodic check MUST NOT be cut.
- **SDK-4** Validate every download before rendering and before replacing cache. A failed or invalid download MUST keep the last-known-good screen.
- **SDK-5** Render the release named by the latest valid manifest, by release ID. Never compare version numbers to decide. Rollbacks MUST reach devices.
- **SDK-6** Unknown components are replaced by their `fallback` or skipped. A component with an unknown action is treated the same way. Each case is reported through diagnostics and MUST NOT crash the host.
- **SDK-7** Cache sits behind an interface: SQLite plus filesystem on mobile, in-memory for Flutter Web.
- **SDK-8** Previously downloaded screens render offline.
- **SDK-9** Accessibility: semantic labels on interactive components and images, text scaling respected, 48 x 48 minimum touch target.
- **SDK-10** Dismissed banners are remembered per banner ID on the device.
- **SDK-11** Analytics events (screen view, button click, SDK error) queue in SQLite, upload in batches with retry, carry a UUID, and contain no direct identifiers. Product analytics (views, clicks) and error reporting each have their own on/off switch in `Pulse.init`.
- **SDK-12** Send `X-Pulse-Key` and `X-Pulse-SDK-Version` on every request.

## 6. Backend

**Model (M1):** organizations, projects, project_members (admin, editor), applications, environments (development, production), sdk_keys, screens, screen_drafts, screen_versions, token_sets, releases, release_screens, environment_pointers, publish_history, media_assets, analytics_events. Every tenant-scoped table carries organization and project IDs even though one tenant is seeded. Releases belong to an application, not to an environment.

- **B-1** Authorize every CMS endpoint by project membership and role on the server.
- **B-2** Validate with the shared contract package before a version is created.
- **B-3** Draft saves never change published versions. Versions and releases are immutable.
- **B-4** Creating a release targets one environment: selected drafts become new screen versions; every unselected screen carries over from the target environment's active release; the release pins a token set; the release is then activated in that environment. A release publishes only if every included screen validates. Promoting activates an existing release of the same application in another environment, unchanged. The M1 path is create in Development, then promote to Production.
- **B-5** Each environment has its own active-release pointer. Activating a release created before the current active one is a rollback; activating a newer one is a publish. Nothing is deleted or overwritten.
- **B-6** In M1, Editors may create releases in Development and view all history. Creating, promoting or rolling back in Production is Admin only.
- **B-7** Every publish and rollback is written to `publish_history`.
- **B-8** SDK endpoints: `GET /v1/sdk/manifest`, `GET /v1/sdk/screens/{screenId}`, `POST /v1/sdk/events`. Both GETs support ETags.
- **B-9** Compatibility: using the SDK version header and the type registry (C-11), remove components whose effective minimum SDK is higher, substituting `fallback` where present. If a screen cannot be served safely, return the documented update-required response.
- **B-10** Rate limit per SDK key; enforce payload size limits. No quotas in M1.
- **B-11** SDK keys are public identifiers, viewable by authorized roles, rotatable and revocable. Rotation creates a new key while the old one stays active until it is revoked. Keys MUST NOT grant CMS access.
- **B-12** Analytics ingestion ignores duplicate event IDs.
- **B-13** Tests seed a second organization and project and prove neither tenant can read or change the other's data.

## 7. CMS

- **CMS-1** Sign in with Better Auth; application and environment switchers; SDK key page (masked, reveal control).
- **CMS-2** Screen list with status per environment.
- **CMS-3** JSON editor with inline schema validation. Visual editor with component tree (add, remove, nest, move up/down), properties form generated from component schemas, and token pickers. Both edit one in-memory screen object.
- **CMS-4** Preview uses the SDK renderer compiled for Flutter Web in an iframe, fed by `postMessage`, with sample provider data. A non-Flutter preview MAY exist only as a temporary stopgap and does not satisfy this rule.
- **CMS-5** Publish dialog: choose screens, target environment, note; show validation results first. Promote an existing Development release to Production.
- **CMS-6** Release history per environment with activate/rollback; publish history view; design token editor; views and clicks per screen and component.
- **CMS-7** Errors name the component and field and say how to fix them.

## 8. Media

- **M-1** Upload through short-lived signed URLs with type and size limits. Binaries never go in PostgreSQL.
- **M-2** Accept JPEG, PNG, WebP, AVIF up to 10 MB and 4096 x 4096 (provisional). Deliver WebP or JPEG only, with a thumbnail. If the schedule slips, processing may shrink to one variant plus a thumbnail, but originals in other formats are never delivered.

## 9. Security

- No backend secrets in the SDK or CMS client bundles. Secrets and configuration come from environment variables; commit only `.env.example`.
- Validate action parameters and URLs. Reject unknown fields.
- Cross-tenant access MUST be covered by automated tests (B-13).
- Dependency scanning in CI from Phase 0. Container scanning is paused until Phase 3 (decision 0007).

## 10. Quality targets (provisional)

Cache render to first frame under 300 ms on a mid-range Android device; manifest p95 under 200 ms; SDK adds under 1.5 MB to a release build.

## 11. Testing

Unit tests for every module; golden tests for every component, rendered with a light and a dark fixture token set; fixture conformance (C-10); backend integration tests against real PostgreSQL for composition, promotion, rollback, compatibility, ETags, roles and tenant isolation; one Playwright test (create, publish, roll back); one emulator test (render, then offline) delivered in Phase 4.

## 12. Acceptance checklist (Milestone 1)

- [ ] SDK integrates into an existing app by following the docs; `PulseScreen` works without a Pulse navigation system.
- [ ] All components and actions work; golden tests pass; List renders provider data and shows its empty state.
- [ ] Unknown content fails safely.
- [ ] A downloaded screen renders offline; an invalid update keeps last-known-good.
- [ ] Updates arrive at launch and on foreground; a rollback reaches devices.
- [ ] An older SDK version gets a filtered screen or fallbacks.
- [ ] A screen is built in either editor; both show schema errors; preview uses Flutter Web.
- [ ] Publish creates immutable versions and a release; carry-over works; environments are independent.
- [ ] Admin can roll back Production; Editor cannot.
- [ ] Uploaded image is optimized and shown offline after first view.
- [ ] Views and clicks are recorded without identifiers.
- [ ] `docker compose up` works from the README; deployment has health checks, logs, error tracking and daily backups.
