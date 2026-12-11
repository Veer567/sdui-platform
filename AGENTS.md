# Pulse: Agents and Prompts

Instructions for AI coding agents working in this repository. Read [`docs/SPEC.md`](docs/SPEC.md) first; it is the source of truth. This file says who does what, in which order, how to use git, and gives the prompt for each phase. Conflicts between the planning documents were resolved in [`docs/decisions/0001`](docs/decisions/0001-reconcile-planning-documents.md).

## 1. Global rules (apply to every agent)

1. Read `docs/SPEC.md` fully before writing code. Cite rule IDs (for example `SDK-5`, `B-4`) in commits and tests.
2. Work on one phase at a time, strictly in order; phases never overlap. Stop when its "Done when" is true and report; do not continue into the next phase.
3. Build only Milestone 1. Never add features, packages or screens that `docs/SPEC.md` does not call for.
4. Edit only the paths your agent owns (section 2). If a change is needed elsewhere, stop and report it.
5. Write tests with the code. A phase is not done while tests, lint or type checks fail.
6. Make small commits with clear messages: `<area>: <what> (<rule IDs>)`. Follow the git workflow in section 3.
7. Record each significant choice in `docs/decisions/NNNN-title.md` (context, decision, consequences). Append a dated entry to `docs/devlog.md` at the end of every phase.
8. Never commit secrets. Use environment variables and `.env.example`.
9. When requirements are unclear, choose the most conservative option, record it, and continue. Do not ask for clarification on small details; do stop and report if a rule conflicts with another rule.
10. Never weaken a validation, test or security rule to make something pass.

## 2. Agents

| Agent | Owns | Responsibility |
|---|---|---|
| Contract | `contract/`, `docs/reference/` | Schemas, type registry, fixtures, TypeScript validator, Dart models, component and action reference |
| SDK | `sdk/` (including `sdk/preview_web/`), `apps/campus_events/` | Renderer, actions, data providers, cache, networking, analytics queue, Flutter Web preview build, demo host app |
| Backend | `backend/`, `docker/`, `.github/`, root tooling files (decision 0003) | API, data model, releases, delivery, media, analytics ingestion, CI, deployment |
| CMS | `cms/` | Editors, preview host (iframe side), publishing UI, dashboards |
| Review | read-only (reports only) | Checks a finished phase against `docs/SPEC.md` and reports gaps |
| Docs | `docs/` (except `decisions/` and `reference/`), `README.md` | Guides, devlog upkeep, architecture diagram |

Shared paths: every agent may add a file to `docs/decisions/` and append to `docs/devlog.md`. Nothing else is shared.

Bootstrap exception: in Phase 0 only, the Backend agent may create placeholder scaffolds in `cms/`, `sdk/`, `apps/` and `contract/` (package manifests, empty app, health check). From Phase 1 on, ownership is strict.

When a phase lists several agents, run them one at a time in the order given, each in its own session, each committing to the same phase branch.

## 3. Git workflow

`main` always holds the last stable, working version. Nothing is developed directly on `main`.

1. **Identity.** Commits use the repository's local git identity, which is already configured. Do not change git config and do not pass `--author`.
2. **Branch from the latest `main`** for every piece of new work:
   - `phase/<n>-<name>` for phase work, for example `phase/1-contract`
   - `feat/<area>-<topic>` for a feature outside a phase, for example `feat/sdk-prefetch`
   - `fix/<area>-<topic>` for bug fixes
   - `docs/<topic>` and `chore/<topic>` for documentation and tooling
   ```
   git switch main && git pull
   git switch -c phase/1-contract
   ```
3. **Commit small and often** on the branch, with the message format from rule 6. Push the branch: `git push -u origin <branch>`.
4. **Merge into `main` only when stable:** the phase's "Done when" is true, CI is green, and the Review agent reports a pass. Merge through a pull request, and keep the phase as one reviewable unit.
5. **Tag stable points** on `main` after each phase merge: `git tag m1-phase-<n> && git push origin m1-phase-<n>`. Fall back to a tag if `main` ever breaks.
6. **Keep branches current.** If `main` moved, merge `main` into the branch and re-run tests before opening the pull request. Delete the branch after it is merged.
7. **Never** force-push `main`, rewrite its history or commit to it directly.

## 4. Prompt template

Every phase prompt below follows this shape: **Role, Read, Goal, Tasks, Constraints, Done when, Report.** Each phase runs on its own `phase/<n>-<name>` branch. After each phase, run the Review prompt (section 6) in a fresh session.

## 5. Phase prompts

### Phase 0: Foundations (Backend agent, then Docs agent)

> You are the Backend agent for Pulse. Read `docs/SPEC.md` and sections 1-3 of `AGENTS.md`.
> **Goal:** a runnable skeleton with CI.
> **Tasks:** create the folder layout from SPEC section 3; pnpm workspaces for `contract`, `backend`, `cms`; `docker-compose.yml` with PostgreSQL and MinIO; NestJS app with a health endpoint; Next.js placeholder; Flutter package `sdk/pulse_flutter` and app `apps/campus_events` using it by path; CI running lint, type-check and tests for TypeScript, `flutter analyze` plus `flutter test` for Dart, and dependency and container vulnerability scanning; `.env.example` files; decision records for stack and layout.
> **Docs agent, after:** README with one-command start; first `docs/devlog.md` entry.
> **Constraints:** no features yet; no secrets committed.
> **Done when:** `docker compose up` starts PostgreSQL, MinIO and the health endpoint; CMS placeholder and Flutter app run; CI is green.
> **Report:** files created, commands to run, decisions recorded.

### Phase 1: Contract (Contract agent)

> You are the Contract agent. Read `docs/SPEC.md` section 4 and rules C-1 to C-13.
> **Goal:** the complete screen contract, validator and fixtures.
> **Tasks:** JSON Schemas for the screen envelope, every M1 component, every action, List binding (`props.items` or `props.provider`, `itemTemplate`, `emptyText`), design tokens, and the reserved localized-text shape; the type registry with the minimum SDK for each component and action type (C-11); a TypeScript validator on Ajv returning errors with component ID and field path, marking each issue fatal or non-fatal (C-12), and enforcing size, depth, count and ID uniqueness; at least 15 valid and 15 invalid fixtures, invalid ones named for the rule they break; Dart models and a Dart validator that reach the same verdict on every fixture (C-10); a component and action reference in `docs/reference/`; a decision record on allowed remote image hosts.
> **Constraints:** no executable content in any schema; do not add component types outside C-3; once Phase 1 is merged into `main`, fixtures are frozen: add a new schema version instead of editing them.
> **Done when:** the validator accepts all valid and rejects all invalid fixtures with clear messages; Dart models parse all valid fixtures and the Dart validator agrees on every fixture.
> **Report:** schema list, fixture list, open questions (update-required response shape).

### Phase 2: SDK renderer (SDK agent)

> You are the SDK agent. Read `docs/SPEC.md` sections 4 and 5. The network does not exist yet.
> **Goal:** the app renders every component from local fixture JSON.
> **Tasks:** public API (SDK-1); component registry with skip and fallback behaviour (SDK-6, C-12); all M1 components with design tokens through a `PulseTheme`; localized-text resolution (C-8); action dispatcher (SDK-2, SDK-10); data providers and static items with item templates and empty state; accessibility (SDK-9); use the Phase 1 Dart validator before rendering; wire `campus_events` to a home fixture with a banner and a `todays_events` list; unit tests; golden tests for every component with a light and a dark fixture token set.
> **Constraints:** never push routes; no network code; no logic in bindings.
> **Done when:** editing a fixture and restarting changes the screen; tapping the banner calls the host navigation callback; all valid fixtures render and all invalid ones fail safely.
> **Report:** public API summary, golden test list, deviations.

### Phase 3: Backend core (Backend agent)

> You are the Backend agent. Read `docs/SPEC.md` sections 6 and 9.
> **Goal:** the full create, promote, rollback and delivery flow behind an API.
> **Tasks:** migrations for the M1 model (all tenant tables carry organization and project IDs; releases belong to an application); Better Auth integration (verify the current recommended NestJS approach first) with a seeded organization, project and Admin; modules `applications`, `environments`, `sdk-keys`, `screens`, `drafts`, `releases`, `tokens`, `sdk-delivery`, `publish-history`; role guards (B-1, B-6); release composition and promotion (B-4); activation and rollback (B-5, B-7); `screenId` equals slug (C-13); SDK endpoints with ETags and compatibility filtering using the type registry (B-8, B-9); decision record for the update-required response; rate limiting and size limits (B-10); key rotation (B-11); integration tests against real PostgreSQL, including a second tenant seeded in tests (B-13).
> **Constraints:** versions and releases are immutable; nothing is deleted on rollback; the validator comes from the `contract` package, never reimplemented.
> **Done when:** with an API client you can create a screen, save a draft, create a release in Development, fetch it through the SDK endpoints, promote it to Production and roll back; tests for composition, promotion, rollback, compatibility, ETags, roles and tenant isolation pass.
> **Report:** endpoint list, test list, open issues.

### Phase 4: SDK networking, cache, compatibility (SDK agent)

> You are the SDK agent. Read `docs/SPEC.md` rules SDK-3 to SDK-8 and SDK-12.
> **Goal:** the app fetches, caches and follows releases.
> **Tasks:** HTTP client with key and version headers; manifest then on-demand screens, plus prefetch of screens listed in `config`; cache interface with SQLite and filesystem implementations plus in-memory for Flutter Web; validate before replacing cache and keep last-known-good; follow release ID (SDK-5); update checks at launch, on foreground (`WidgetsBindingObserver`) and on a timer; handle update-required by keeping cache and reporting a diagnostic; decision record for cache eviction, size limit and update interval (O-07); tests for replacement, offline, rollback following and old-SDK filtering; the emulator test (render, then offline).
> **Constraints:** never decide freshness by version order.
> **Done when:** a screen published via the API appears after returning to the app, renders in airplane mode, a rollback reaches the device, and an older SDK version gets the fallback component.
> **Report:** cache schema, timings, deviations.

### Phase 5: CMS (CMS agent, with one SDK sub-step)

> You are the CMS agent. Read `docs/SPEC.md` section 7. Build in three steps and report after each.
> **Step 1:** sign-in, application and environment switchers, SDK key page, screen list, JSON editor (Monaco with contract schemas) and draft saving.
> **Step 2a (SDK agent, first):** `sdk/preview_web` (SDK renderer on Flutter Web with the in-memory cache) that receives draft JSON and sample provider data by `postMessage`; decision record for the message protocol.
> **Step 2b:** component tree panel, properties form generated from component schemas, token pickers, synchronized JSON and visual editing, the preview iframe using `sdk/preview_web`, validation errors linked to component and field.
> **Step 3:** publish dialog with validation results, promote to Production, release history with activate and rollback, publish history, token editor, Playwright test (create, publish to Development, roll back).
> **Constraints:** never hide controls as a substitute for server authorization; reuse the contract package for all validation; a non-Flutter preview may be a stopgap only (CMS-4).
> **Done when:** a screen is built in the CMS, previewed, published to Development, seen on a device, promoted to Production and rolled back without an API client.
> **Report:** screens built, test results, gaps.

### Phase 6: Media and analytics (Backend, then SDK, then CMS agent)

> **Backend part:** signed upload URLs with limits (M-1); direct upload; sharp processing into WebP and JPEG variants plus thumbnail (M-2); metadata in PostgreSQL; event ingestion with duplicate handling (B-12). **SDK part:** image download and caching; event queue and batching with the two analytics switches (SDK-11). **CMS part:** image picker; views and clicks per screen and component for 7 and 30 days.
> **Done when:** an uploaded image appears in a published screen and loads offline after first view; a button tap increments its count in the CMS.

### Phase 7: Demo app, deployment, documentation (SDK, then Backend, then Docs agent)

> **SDK agent:** finish `campus_events` with home, event detail and about screens managed by Pulse, an events data provider and a native `register` host action. **Backend agent:** deployment with health checks, logs, error tracking and daily database backups (verify hosting options first and record the decision, O-10). **Docs agent:** README with architecture diagram, local setup, SDK integration guide, link to the component and action reference, publish, promote and rollback guide.
> **Done when:** every item in `docs/SPEC.md` section 12 is checked against the deployed system.

## 6. Review prompt (run after every phase, new session)

> You are the Review agent. Do not change code. Read `docs/SPEC.md` and the diff of the phase branch against `main`. For each rule ID that applies, mark Met, Partly met or Not met with evidence (file and test). List scope creep (anything built that is not in `docs/SPEC.md`), missing tests, weakened validation, security issues, undocumented decisions and edits outside the owning agent's paths. End with a clear pass or fail for the phase and the exact fixes needed. Only a pass allows the branch to be merged into `main`.

## 7. When an agent is stuck

Stop and report: what was attempted, what failed, which rule ID is affected, and the two smallest options for moving forward. Do not work around a rule.
