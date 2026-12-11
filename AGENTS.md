# Pulse: Agents and Prompts

Instructions for AI coding agents working in this repository. Read `SPEC.md` first; it is the source of truth. This file says who does what, in which order, and gives the prompt for each phase.

## 1. Global rules (apply to every agent)

1. Read `SPEC.md` fully before writing code. Cite rule IDs (for example `SDK-5`, `B-4`) in commits and tests.
2. Work on one phase at a time. Stop when its "Done when" is true and report; do not continue into the next phase.
3. Build only Milestone 1. Never add features, packages or screens that `SPEC.md` does not call for.
4. Edit only the directories your agent owns (section 2). If a change is needed elsewhere, stop and report it.
5. Write tests with the code. A phase is not done while tests, lint or type checks fail.
6. Make small commits with clear messages: `<area>: <what> (<rule IDs>)`.
7. Record each significant choice in `docs/decisions/NNNN-title.md` (context, decision, consequences). Append a dated entry to `docs/devlog.md` at the end of every phase.
8. Never commit secrets. Use environment variables and `.env.example`.
9. When requirements are unclear, choose the most conservative option, record it, and continue. Do not ask for clarification on small details; do stop and report if a rule conflicts with another rule.
10. Never weaken a validation, test or security rule to make something pass.

## 2. Agents

| Agent | Owns | Responsibility |
|---|---|---|
| Contract | `contract/` | Schemas, fixtures, TypeScript validator, Dart models |
| SDK | `sdk/`, `apps/campus_events/` | Renderer, actions, data providers, cache, networking, analytics queue, demo host app |
| Backend | `backend/`, `docker/` | API, data model, releases, delivery, media, analytics ingestion |
| CMS | `cms/` | Editors, preview, publishing UI, dashboards |
| Review | read-only (reports only) | Checks a finished phase against `SPEC.md` and reports gaps |
| Docs | `docs/`, README | Guides, reference, devlog, architecture diagram |

## 3. Prompt template

Every phase prompt below follows this shape: **Role, Read, Goal, Tasks, Constraints, Done when, Report.** After each phase, run the Review prompt (section 5) in a fresh session.

## 4. Phase prompts

### Phase 0: Foundations (Backend agent, with Docs)

> You are the Backend agent for Pulse. Read `SPEC.md` and sections 1-3 of `AGENTS.md`.
> **Goal:** a runnable skeleton with CI.
> **Tasks:** create the folder layout from SPEC section 3; pnpm workspaces for `contract`, `backend`, `cms`; `docker-compose.yml` with PostgreSQL and MinIO; NestJS app with a health endpoint; Next.js placeholder; Flutter package `sdk/pulse_flutter` and app `apps/campus_events` using it by path; CI running lint, type-check and tests for TypeScript and `flutter analyze` plus `flutter test` for Dart; `.env.example` files; README with one-command start; `docs/devlog.md`; decision records for stack and layout.
> **Constraints:** no features yet; no secrets committed.
> **Done when:** `docker compose up` starts PostgreSQL, MinIO and the health endpoint; CMS placeholder and Flutter app run; CI is green.
> **Report:** files created, commands to run, decisions recorded.

### Phase 1: Contract (Contract agent)

> You are the Contract agent. Read `SPEC.md` section 4 and rules C-1 to C-10.
> **Goal:** the complete screen contract, validator and fixtures.
> **Tasks:** JSON Schemas for the screen envelope, every M1 component, every action, List binding, design tokens, and the reserved localized-text shape; a TypeScript validator on Ajv returning errors with component ID and field path and enforcing size, depth and count limits; at least 15 valid and 15 invalid fixtures, invalid ones named for the rule they break; Dart models (generate with quicktype, or hand-write and rely on fixtures); a component and action reference in `docs/`.
> **Constraints:** no executable content in any schema; do not add component types outside C-3; do not change published fixtures later, add a new schema version instead.
> **Done when:** the validator accepts all valid and rejects all invalid fixtures with clear messages; Dart models parse all valid fixtures.
> **Report:** schema list, fixture list, open questions (binding syntax, update-required response shape).

### Phase 2: SDK renderer (SDK agent)

> You are the SDK agent. Read `SPEC.md` sections 4 and 5. The network does not exist yet.
> **Goal:** the app renders every component from local fixture JSON.
> **Tasks:** public API (SDK-1); component registry with skip and fallback behaviour (SDK-6); all M1 components with design tokens through a `PulseTheme`; action dispatcher (SDK-2, SDK-10); data providers with item templates and empty state; accessibility (SDK-9); Dart-side validation of depth, count and required fields; wire `campus_events` to a home fixture with a banner and a `todays_events` list; unit tests; golden tests for every component in light and dark tokens.
> **Constraints:** never push routes; no network code; no logic in bindings.
> **Done when:** editing a fixture and restarting changes the screen; tapping the banner calls the host navigation callback; all valid fixtures render and all invalid ones fail safely.
> **Report:** public API summary, golden test list, deviations.

### Phase 3: Backend core (Backend agent)

> You are the Backend agent. Read `SPEC.md` sections 6 and 9.
> **Goal:** the full publish, rollback and delivery flow behind an API.
> **Tasks:** migrations for the M1 model (all tenant tables carry organization and project IDs); Better Auth integration (verify the current recommended NestJS approach first) with a seeded organization, project and Admin; modules `applications`, `environments`, `sdk-keys`, `screens`, `drafts`, `releases`, `tokens`, `sdk-delivery`, `publish-history`; role guards (B-1, B-6); release composition (B-4); activation and rollback (B-5, B-7); SDK endpoints with ETags and compatibility filtering (B-8, B-9); decision record for the update-required response; rate limiting and size limits (B-10); integration tests against real PostgreSQL.
> **Constraints:** versions and releases are immutable; nothing is deleted on rollback; the validator comes from the `contract` package, never reimplemented.
> **Done when:** with an API client you can create a screen, save a draft, publish to Development, fetch it through the SDK endpoints, publish to Production and roll back; tests for composition, rollback, compatibility, ETags and roles pass.
> **Report:** endpoint list, test list, open issues.

### Phase 4: SDK networking, cache, compatibility (SDK agent)

> You are the SDK agent. Read `SPEC.md` rules SDK-3 to SDK-8 and SDK-12.
> **Goal:** the app fetches, caches and follows releases.
> **Tasks:** HTTP client with key and version headers; manifest then on-demand screens, optional prefetch; cache interface with SQLite and filesystem implementations plus in-memory for Flutter Web; validate before replacing cache and keep last-known-good; follow release ID (SDK-5); update checks at launch, on foreground (`WidgetsBindingObserver`) and on a timer; handle update-required by keeping cache and reporting a diagnostic; tests for replacement, offline, rollback following and old-SDK filtering.
> **Constraints:** never decide freshness by version order.
> **Done when:** a screen published via the API appears after returning to the app, renders in airplane mode, a rollback reaches the device, and an older SDK version gets the fallback component.
> **Report:** cache schema, timings, deviations.

### Phase 5: CMS (CMS agent)

> You are the CMS agent. Read `SPEC.md` section 7. Build in three steps and report after each.
> **Step 1:** sign-in, application and environment switchers, SDK key page, screen list, JSON editor (Monaco with contract schemas) and draft saving.
> **Step 2:** component tree panel, properties form generated from component schemas, token pickers, synchronized JSON and visual editing, `sdk/preview_web` (SDK renderer on Flutter Web) embedded by iframe with `postMessage`, validation errors linked to component and field.
> **Step 3:** publish dialog with validation results, release history with activate and rollback, publish history, token editor, Playwright test (create, publish to Development, roll back).
> **Constraints:** never hide controls as a substitute for server authorization; reuse the contract package for all validation.
> **Done when:** a screen is built in the CMS, previewed, published to Development, seen on a device, published to Production and rolled back without an API client.
> **Report:** screens built, test results, gaps.

### Phase 6: Media and analytics (Backend and SDK agents, one at a time)

> **Backend part:** signed upload URLs with limits (M-1); direct upload; sharp processing into WebP and JPEG variants plus thumbnail (M-2); metadata in PostgreSQL; event ingestion with duplicate handling (B-12). **CMS part:** image picker; views and clicks per screen and component for 7 and 30 days. **SDK part:** image download and caching; event queue and batching (SDK-11).
> **Done when:** an uploaded image appears in a published screen and loads offline after first view; a button tap increments its count in the CMS.

### Phase 7: Demo app, deployment, documentation (SDK and Docs agents)

> **SDK agent:** finish `campus_events` with home, event detail and about screens managed by Pulse, an events data provider and a native `register` host action. **Docs agent:** README with architecture diagram, local setup, SDK integration guide, component and action reference, publish and rollback guide. **Backend agent:** deployment with health checks, logs, error tracking and daily database backups (verify hosting options first and record the decision).
> **Done when:** every item in `SPEC.md` section 12 is checked against the deployed system.

## 5. Review prompt (run after every phase, new session)

> You are the Review agent. Do not change code. Read `SPEC.md` and the diff for the phase just completed. For each rule ID that applies, mark Met, Partly met or Not met with evidence (file and test). List scope creep (anything built that is not in `SPEC.md`), missing tests, weakened validation, security issues and undocumented decisions. End with a clear pass or fail for the phase and the exact fixes needed.

## 6. When an agent is stuck

Stop and report: what was attempted, what failed, which rule ID is affected, and the two smallest options for moving forward. Do not work around a rule.
