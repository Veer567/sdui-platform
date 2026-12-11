# Pulse — Milestone 1 Implementation Plan

Vir · Version 1.0 draft · 8 December 2026 · Based on V1 Requirements Specification 1.1

> **Status note (2026-12-11).** This plan is guidance. [`SPEC.md`](SPEC.md) and [`AGENTS.md`](../AGENTS.md) win where they disagree. Lines changed to remove contradictions are marked *(reconciled)*; the full list is in [decision 0001](decisions/0001-reconcile-planning-documents.md).

## 1. Overview

This plan turns Milestone 1 of the revised specification into ordered phases, tasks and checkpoints. Milestone 1 ends when a developer can integrate the SDK into a real Flutter app, an editor can build a screen in the CMS, publish it to Development, verify it on a device, publish the same release to Production and roll it back, with offline caching and safe handling of old app versions.

**Assumed capacity:** 15–20 hours per week alongside the internship and final year. **Estimated duration:** 14 weeks, including one buffer week. Each phase ends with something that runs and can be demonstrated.

### 1.1 Working principles

- **Contract first.** Nothing is built before the screen schema exists, because the SDK, backend and CMS all depend on it.
- **Renderer before infrastructure.** The SDK renders local fixtures before any server exists. This proves the core idea early.
- **Always runnable.** At the end of every phase the whole system starts with one command and the latest demo still works.
- **Thin vertical slices.** Prefer one feature working end to end over three half-built layers.
- **Write decisions down.** Each significant choice gets a short decision record (section 6).

## 2. Repository structure

One Git repository with TypeScript packages managed by pnpm workspaces and Flutter packages alongside.

```
pulse/
├── contract/            # JSON Schemas, fixtures, TS validator (shared)
│   ├── schemas/         # screen, components, actions, tokens
│   ├── fixtures/        # valid/ and invalid/ example screens
│   └── src/             # validator built on Ajv
├── backend/             # NestJS app
├── cms/                 # Next.js app
├── sdk/
│   ├── pulse_flutter/   # the Flutter SDK package
│   └── preview_web/     # Flutter Web build used by the CMS preview
├── apps/
│   └── campus_events/   # demo host app using the SDK
├── docker/              # compose files, local MinIO and Postgres config
├── docs/
│   ├── decisions/       # decision records
│   └── devlog.md
└── .github/workflows/   # CI
```

## 3. Timeline at a glance

| Phase | Weeks | Outcome |
| --- | --- | --- |
| 0. Foundations | 1 | Repo, Docker Compose, CI and conventions in place |
| 1. Contract | 2 | Complete schema, fixtures and validator |
| 2. SDK renderer | 3–4 | Flutter app renders every component from local JSON |
| 3. Backend core | 5–6 | Screens, drafts, versions, releases, rollback and SDK delivery API |
| 4. SDK networking and cache | 7 | App fetches, caches, works offline, follows rollback, handles old SDKs |
| 5. CMS | 8–10 | Sign-in, JSON and visual editing, Flutter Web preview, publishing |
| 6. Media and analytics | 11 | Image upload pipeline; views and clicks recorded |
| 7. Demo app, deployment, docs | 12–13 | Deployed system, campus events app, README and demo video |
| Buffer | 14 | Catch-up, bug fixing, polish |

## 4. Phases

### Phase 0 — Foundations (week 1)

**Tasks**

- Create the repository and folder structure above; set up pnpm workspaces for `contract`, `backend` and `cms`.
- Write `docker-compose.yml` with PostgreSQL and MinIO (local S3-compatible storage standing in for Cloudflare R2).
- Scaffold the NestJS app with a health endpoint and the Next.js app with a placeholder page.
- Create the Flutter SDK package and the `campus_events` app depending on it by path.
- Set up CI: lint, type-check and test for TypeScript packages; `flutter analyze` and `flutter test` for Dart packages; dependency and container vulnerability scanning *(reconciled, SPEC §9)*.
- Add formatting and lint configuration, commit conventions, `.env.example` files and a README with the one-command start.
- Write decision records for the stack and repository layout.

**Done when:** `docker compose up` starts PostgreSQL, MinIO and the backend health endpoint; the CMS placeholder runs; the Flutter app launches; CI is green.

### Phase 1 — Contract (week 2)

The most important week. Every later phase builds on these definitions.

**Tasks**

- Write the JSON Schema for the screen envelope: `schemaVersion`, `screenId`, `root`.
- Write a schema for each M1 component: Text, Image, Button, Card, Column, Row, Container, List, Divider, Banner. Each component has `id`, `type`, `props`, optional `children` (only where allowed), optional `action`, optional `minSdk` and optional `fallback`.
- Write schemas for the four actions: `navigate` (screenId, params), `external_url` (http/https only), `host_action` (name, params) and `dismiss`.
- Define List data binding: `provider` name, `itemTemplate`, `emptyText`, and the `{{item.field}}` lookup syntax (open item O-11).
- Define design token references (`color.*`, `text.*`, `space.*`) and the token set schema.
- Reserve the localized-text shape (string or map of locale to string) for M2.
- Encode limits: maximum depth 12, maximum 300 components, payload 256 KB (checked by the validator, since JSON Schema cannot express all of them).
- Write the TypeScript validator using Ajv, returning errors with component ID and field path, each marked fatal or non-fatal *(reconciled, C-12)*.
- Write the type registry: the minimum SDK for each component and action type *(reconciled, C-11)*.
- Static List items live in `props.items`; every component, including `itemTemplate` and `fallback`, has a unique `id` *(reconciled, C-2, C-5)*.
- Create fixtures: at least 15 valid screens and 15 invalid ones, each invalid fixture named for the rule it breaks.
- Generate Dart models from the schemas (for example with quicktype). If the generated code is awkward, hand-write the Dart models and rely on fixture tests for conformance. The Dart validator must reach the same verdict as the TypeScript one on every fixture *(reconciled, C-10)*.
- Write the component and action reference in `docs/` as you go.

**Done when:** the validator accepts every valid fixture and rejects every invalid one with a clear message; Dart models parse every valid fixture.

### Phase 2 — SDK renderer (weeks 3–4)

No network yet. The app renders fixtures bundled as assets.

**Tasks**

- Define the public API: `Pulse.init(config)`, `PulseScreen(screenId:)`, and registration of navigation callback, host actions, data providers, loading and error builders, and a diagnostics callback.
- Build the component registry: a map from type name to builder, with unknown types skipped (or fallback used) and reported.
- Implement all M1 components, resolving design tokens through a `PulseTheme` built from the token set.
- Implement the action dispatcher: navigation through the host callback, URL launching with validation, host actions by name, and banner dismissal remembered per banner ID.
- Implement data providers and item templates with plain field lookup; show the empty state when the provider is missing or returns nothing.
- Apply accessibility rules: semantic labels, text scaling and 48 × 48 minimum touch targets.
- Validate parsed screens with the full Dart validator from Phase 1 before rendering *(reconciled, C-10)*.
- Wire the `campus_events` app to render a home screen fixture with a Banner and a List fed by a `todays_events` provider.
- Tests: unit tests for parsing, registry, actions and bindings; golden tests for every component with a light and a dark fixture token set *(reconciled: no dark mode in the token schema)*; all valid fixtures render without exceptions; all invalid fixtures fail safely.

**Done when:** editing a fixture file and restarting the app changes the screen with no Dart changes; tapping the banner calls the host navigation callback; the event list renders host data.

**Demo checkpoint 1:** record a short clip of a JSON edit changing the app.

### Phase 3 — Backend core (weeks 5–6)

**Tasks**

- Create database migrations for the M1 data model (section 5.1), including organization and project IDs even though one tenant is seeded.
- Integrate Better Auth for CMS sign-in (verify the current recommended way to use it with NestJS before starting). Seed one organization, one project and an Admin user.
- Build feature modules: `applications`, `environments`, `sdk-keys`, `screens`, `drafts`, `releases`, `tokens`, `sdk-delivery`, `publish-history`.
- Implement authorization guards checking project membership and role on every CMS endpoint; Production create, promote and rollback are Admin only *(reconciled, B-6)*.
- Implement release creation using the composition rule: selected drafts become new screen versions; unselected screens carry over from the target environment's active release; the release also pins the token set version.
- Implement promotion: activate an existing release of the same application in another environment, unchanged (Development → Production) *(reconciled, B-4)*.
- Implement activation and rollback as an update of the environment pointer, recorded in publish history.
- Implement SDK delivery: SDK key lookup, manifest with release ID, token set and screen versions; screen endpoint with compatibility filtering by the client's SDK version header; ETags on both.
- Define the update-required response for screens that cannot be served safely (decision record).
- Add rate limiting per SDK key and request size limits.
- Tests: integration tests for release composition, promotion, rollback, compatibility filtering, ETag behaviour, role checks and tenant isolation with a second tenant seeded in tests, run against a real PostgreSQL in CI *(reconciled, B-13)*.

**Done when:** using an API client, you can create a screen, save a draft, publish to Development, fetch it through the SDK endpoints, promote the same release to Production and roll back.

### Phase 4 — SDK networking, cache and compatibility (week 7)

**Tasks**

- Add an HTTP client sending the SDK key and SDK version headers.
- Fetch the manifest, then screens on demand; support prefetching listed critical screens.
- Build the cache behind an interface: SQLite (sqflite) on mobile for manifest, screens and metadata; filesystem for images; an in-memory implementation for the web preview, where SQLite is not used.
- Validate new content before replacing cached content; keep last-known-good on any failure.
- Follow the release ID from the manifest, never version ordering, so rollbacks apply.
- Trigger update checks at launch, on return to foreground (`WidgetsBindingObserver`) and on a periodic timer.
- Handle the update-required response by keeping cached content and reporting a diagnostic.
- Tests: cache replacement and last-known-good, offline rendering, rollback following, and compatibility filtering with a simulated old SDK version; the emulator test (render, then offline) *(reconciled, SPEC §11)*.

**Done when:** a screen published from the API appears on the device after returning to the app; it still renders in airplane mode; a rollback reaches the device; an app reporting an older SDK version gets the fallback component.

**Demo checkpoint 2:** publish from the API, pull the app to foreground, see the change; then roll back.

### Phase 5 — CMS (weeks 8–10)

**Week 8 — Shell and JSON editing**

- Sign-in with Better Auth; layout with application and environment switchers.
- Application, environment and SDK key pages (keys masked with a reveal control).
- Screen list with status (draft changes, published version per environment).
- JSON editor using Monaco with the contract schemas for inline validation; save draft.

**Week 9 — Visual editor and preview**

- Component tree panel: add, remove, select, nest, and move up or down.
- Properties panel generated from each component's schema, including token pickers and action editors.
- Keep the visual and JSON editors synchronized through one in-memory screen object.
- Build `preview_web` (the SDK renderer compiled for Flutter Web; built by the SDK agent, *reconciled*) and embed it in an iframe; send the draft JSON with `postMessage`; use sample data for providers.
- Show validation errors linked to the component and field.

**Week 10 — Publishing**

- Publish dialog: choose screens to include, target environment and note; show validation results before confirming. Promote an existing Development release to Production *(reconciled, B-4)*.
- Release history per environment with rollback (Admin only for Production).
- Design token editor for the project.
- Publish history view.
- Tests: component tests for both editors; an end-to-end test (Playwright) that creates a screen, publishes to Development and rolls back.

**Done when:** a screen can be built entirely in the CMS, previewed, published to Development, seen on a device, published to Production and rolled back, with no API client involved.

**Demo checkpoint 3:** the full loop recorded from CMS to phone.

### Phase 6 — Media and analytics (week 11)

**Media tasks**

- Backend endpoint issuing short-lived signed upload URLs with type and size limits.
- Direct upload from the CMS to MinIO locally (R2 in deployment).
- Processing with sharp: validate, resize, compress and produce WebP and JPEG variants and a thumbnail; store metadata in PostgreSQL.
- Image picker in the properties panel; the SDK downloads and caches images through the CDN URL.

**Analytics tasks**

- SDK event queue persisted in SQLite; batch upload on size or interval with retry; each event has a UUID.
- Events: screen view, button click, SDK error. No direct identifiers.
- Backend ingestion endpoint inserting with conflict-ignore on event ID.
- Simple CMS view: views and clicks per screen and per component over the last 7 and 30 days.

**Done when:** an uploaded image appears in a published screen and loads offline after first view; tapping a button increments its count in the CMS.

### Phase 7 — Demo app, deployment and documentation (weeks 12–13)

**Tasks**

- Finish the `campus_events` app: home, event detail and an about screen managed by Pulse; events list from a host data provider backed by a small mock or real API; a host action for “register” handled natively.
- Choose and verify hosting (open item O-10), then deploy the backend, CMS, database and storage. Configure environment variables, health checks, logs, error tracking and daily backups.
- Write documentation: README with architecture diagram, local setup, SDK integration guide, component and action reference, publishing and rollback guide.
- Record the demo video: build a screen in the CMS, publish, see it on a phone, show offline mode, roll back.
- Write a project summary for the portfolio and a LinkedIn post drawn from the devlog.

**Done when:** every Milestone 1 acceptance criterion in specification section 24.1 is checked off against the deployed system.

### Buffer (week 14)

Reserved for overruns, bug fixing and polish. If it is not needed, use it to start Milestone 2 planning.

## 5. Technical reference

### 5.1 Milestone 1 data model

| Table | Key fields |
| --- | --- |
| organizations | id, name |
| projects | id, organization\_id, name |
| project\_members | project\_id, user\_id, role (admin, editor) |
| applications | id, project\_id, name |
| environments | id, application\_id, kind (development, production) |
| sdk\_keys | id, environment\_id, key, status, created\_at, last\_used\_at, revoked\_at |
| screens | id, application\_id, slug, created\_at |
| screen\_drafts | screen\_id, content (jsonb), updated\_by, updated\_at |
| screen\_versions | id, screen\_id, number, content (jsonb), schema\_version, min\_sdk, created\_by, created\_at |
| token\_sets | id, project\_id, version, content (jsonb) |
| releases | id, application\_id, token\_set\_id, note, created\_by, created\_at |
| release\_screens | release\_id, screen\_version\_id |
| environment\_pointers | environment\_id, release\_id, updated\_by, updated\_at |
| publish\_history | id, environment\_id, release\_id, action (publish, rollback), actor, at |
| media\_assets | id, project\_id, storage\_key, variants (jsonb), width, height, mime, created\_by |
| analytics\_events | event\_id (unique), environment\_id, screen\_id, component\_id, type, sdk\_version, occurred\_at |

Better Auth manages user and session tables separately.

*(Reconciled.)* Every tenant-scoped table above also carries `organization_id` and `project_id`. Releases belong to an application, so one release can be active in Development and Production at once. `screens.slug` is the contract's `screenId`.

### 5.2 Milestone 1 API surface

**SDK endpoints** (headers: `X-Pulse-Key`, `X-Pulse-SDK-Version`)

| Method and path | Purpose |
| --- | --- |
| GET /v1/sdk/manifest | Active release ID, token set and screen versions; ETag |
| GET /v1/sdk/screens/{screenId} (screenId = screen slug) | Screen content filtered for the SDK version; ETag; update-required response when unsafe |
| POST /v1/sdk/events | Batch analytics upload |

**CMS endpoints** (session authentication)

| Method and path | Purpose |
| --- | --- |
| GET, POST /v1/applications | List and create applications |
| GET /v1/applications/{id}/environments | Environments with active release |
| POST /v1/environments/{id}/keys, POST /v1/keys/{id}/revoke | Create and revoke SDK keys |
| GET, POST /v1/applications/{id}/screens | List and create screens |
| GET, PUT /v1/screens/{id}/draft | Load and save the draft |
| POST /v1/screens/validate | Validate content without saving |
| POST /v1/applications/{id}/releases | Create a release from selected drafts for a target environment |
| GET /v1/environments/{id}/releases | Release history |
| POST /v1/environments/{id}/activate | Activate a release: promote, publish or rollback |
| GET, PUT /v1/projects/{id}/tokens | Read and update the token set |
| POST /v1/media/upload-url, POST /v1/media/{id}/complete | Media upload flow |
| GET /v1/analytics/screens/{id} | View and click counts |

### 5.3 Phase dependencies

Phase 1 blocks every later phase. Phases run strictly in order, with no overlap *(reconciled, SPEC §0)*. Phase 4 needs Phases 2 and 3. Phase 5 needs Phase 3 and uses the Phase 2 renderer for preview. Phase 6 needs Phases 3, 4 and 5. Phase 7 needs everything.

## 6. Decision records to write

- Monorepo layout and package manager.
- JSON Schema with Ajv as the contract format, and how Dart models are produced.
- Binding syntax for data providers (O-11).
- Compatibility model: `minSdk`, type registry, fallbacks and the update-required response.
- Allowed hosts for remote images.
- Reconciliation of the planning documents (written: 0001).
- Release composition and carry-over rule.
- Cache interface and SQLite schema; eviction, size limit and update interval (O-07).
- Flutter Web preview and the `postMessage` protocol.
- Image formats and delivery variants (O-01).
- Hosting providers (O-10).

## 7. Risks and what to cut if behind

| Risk | Response |
| --- | --- |
| Schema keeps changing during Phases 2–5 | Increment `schemaVersion` and update fixtures; never edit published fixtures in place |
| Flutter Web preview harder than expected | A simplified React preview may be a temporary stopgap, but M1 is not done until the Flutter Web preview works (CMS-4) *(reconciled)* |
| Better Auth integration friction | Time-box to two days; use its documented Node setup in front of NestJS if needed |
| Visual editor takes longer | Keep the JSON editor and tree panel; postpone generated property forms for complex props |
| Schedule slips | Cut in this order: analytics dashboard (keep raw counts), image processing variants (keep one WebP or JPEG variant plus thumbnail; never deliver originals). The periodic update timer is not cut (SDK-3) *(reconciled)* |

The SDK renderer, contract, releases with rollback, caching and compatibility are never cut. They are the core of the project.

## 8. First week checklist

- Create the repository and folder structure.
- Add `docker-compose.yml` with PostgreSQL and MinIO.
- Scaffold NestJS with a health endpoint and Next.js with a placeholder.
- Create the Flutter SDK package and `campus_events` app.
- Set up CI for TypeScript and Dart.
- Write the README start instructions and the first two decision records.
- Start `docs/devlog.md` with the first entry.
- Begin the screen envelope and Text component schemas so Phase 1 starts on day one of week 2.
