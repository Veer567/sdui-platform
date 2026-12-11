# 0001: Reconcile the planning documents

- Status: Accepted
- Date: 2026-12-11
- Affects: `docs/SPEC.md`, `AGENTS.md`, `docs/implementation-plan-m1.md`, `docs/requirements-v1.1.md`, `docs/demo.html`

## Context

Five documents describe Milestone 1: the requirements specification (1.1), the implementation plan, `SPEC.md`, `AGENTS.md` and an HTML demo. They were written at different times and disagree in places. Some conflicts would block an agent outright. For example, `AGENTS.md` asks one agent to edit a directory owned by another, and the Dart validator is required to agree with the TypeScript validator while also being told to skip unknown components.

## Decision

**Precedence:** `docs/SPEC.md` > `AGENTS.md` > `docs/implementation-plan-m1.md` > `docs/requirements-v1.1.md`. `docs/demo.html` is illustrative only.

Each conflict below was resolved in favour of the option that is safer, simpler or easier to test. Where the resolution changes a rule, `SPEC.md` and `AGENTS.md` were updated, and the new or changed rule IDs are listed.

### Contract

| # | Conflict | Decision | Rule |
|---|---|---|---|
| 1 | C-2 requires `id` on every component, but the illustrative examples give `itemTemplate` no `id`, and the demo gives no component an `id`. | Every component has an `id`, including `fallback` and `itemTemplate` subtrees. IDs are unique within a screen. Examples and the demo were fixed. Reason: analytics (SDK-11), dismissal (SDK-10) and error messages (CMS-7) all key on the component ID. | C-2 |
| 2 | C-2 lists the allowed component fields but not `itemTemplate`, while C-5 and the examples use it. C-5 says "static `items`" without saying where they go. | `itemTemplate` is a component field allowed only on `list`, like `children`. Static items go in `props.items`, which is an array of flat key-value objects. `props.items` and `props.provider` are mutually exclusive. Both are rendered through `itemTemplate`. | C-2, C-5 |
| 3 | Banner has `props.dismissible` and also a single `action`. It is unclear how "dismiss" relates to a banner whose action is `navigate`. | `props.dismissible: true` shows a close control that performs dismiss. `dismiss` may also be the banner's own `action`. `dismiss` is valid only on `banner`. | C-4 |
| 4 | Requirements 8.8 says every component *and action* declares a minimum SDK, but C-2 and B-9 only cover per-instance component `minSdk`. | The contract package holds a type registry with the SDK version that introduced each component and action type. The effective minimum is the higher of the type minimum and the instance `minSdk`. A component whose action is unsupported is treated as unsupported: its fallback is used, or it is removed. A button that does nothing is worse than no button. | C-11 |
| 5 | C-10 requires the TypeScript and Dart validators to agree on every fixture, but SDK-6 tells the SDK to skip unknown types rather than reject the screen. Phase 2 asks only for depth, count and required-field checks in Dart. | Agreement means the same *verdict* (valid or invalid) on every fixture. So the Dart validator must implement the full rules, not just depth, count and required fields. The SDK then splits issues into two kinds. Structural errors (bad envelope, missing `id`/`type`, bad action parameters, disallowed URL schemes, limits) are fatal: the screen is rejected and the last-known-good stays. Unknown component or action types are not fatal: they are skipped or replaced by their fallback, and reported. | C-10, C-12, SDK-6 |
| 6 | C-8 reserves a locale-map text shape for M2 but does not say what an M1 SDK does if it receives one. If the M1 SDK rejects it, M2 content would break apps already in the field, which defeats the reservation. | The M1 CMS writes plain strings only. The M1 SDK renders a map by choosing the exact device locale, then the device language, then the first entry. It also reports a diagnostic. | C-8 |
| 7 | `screenId` (contract), `{id}` (SPEC B-8), `{screenId}` (plan API) and `slug` (data model) name the same thing differently. | The contract `screenId` is the screen's `slug`, unique per application. SDK endpoints and `navigate.screenId` use it. The backend rejects a draft whose `screenId` does not match the screen's slug. | C-13, B-8 |
| 8 | Phase 2 asks for goldens "in light and dark tokens", but the token schema has a single set and no dark mode. | Goldens use two *fixture* token sets, one light and one dark, to prove that tokens are resolved. Dark mode is not added to the M1 token schema. | §11 |

### Backend and publishing

| # | Conflict | Decision | Rule |
|---|---|---|---|
| 9 | The M1 flow is "publish to Development, then publish *the same release* to Production", but B-4 composes a release from the *target* environment's active release, so a Production publish would create a different release. | Releases belong to an application, not an environment. There are two operations. **Create** composes a release against one target environment's active release and activates it there. **Promote** activates an existing release of the same application in another environment, unchanged. The M1 golden path is create in Development, then promote to Production. | B-4, B-5 |
| 10 | The requirements let Editors publish to Production "if project policy allows", but M1 has no policy setting and the approval workflow is M2. | In M1, Editors publish to Development only. Production create, promote and rollback are Admin only. Editors can view all history. This is the most conservative reading, and it still meets every M1 acceptance item. | B-6 |
| 11 | B-5 says "activating any earlier release is a rollback" but does not define "earlier". | A rollback is activating a release that was created before the environment's current active release. Activating a newer one is a publish. The backend may compare creation times. SDK-5 forbids version comparison only on the device. | B-5 |
| 12 | SPEC requires organization and project IDs on every tenant-scoped table, but the plan's data model lists them only on a few tables. | SPEC wins, because it lets M2 add row-level security without schema rewrites. The plan table is annotated. | §6 |
| 13 | SPEC §9 requires automated cross-tenant tests, but neither the plan nor `AGENTS.md` schedules them, and M1 seeds one tenant. | Phase 3 seeds a second organization and project *in tests only* and proves that neither tenant can read or change the other's data. | B-13 |
| 14 | The requirements list per-key quotas, but SPEC lists quotas as out of scope. | Rate limiting per key is in scope (B-10). Quotas are out of scope. | B-10 |
| 15 | The requirements ask for key rotation "with an overlap period", but the API has only create and revoke. | Rotation means creating a new key while the old one stays active, then revoking the old key. This gives the overlap without new endpoints. | B-11 |

### SDK

| # | Conflict | Decision | Rule |
|---|---|---|---|
| 16 | The requirements list operational analytics for M1 (latency, cache hit rate, download success), but SPEC lists only screen view, button click and SDK error. | SPEC wins. Operational metrics go to M2. | SDK-11 |
| 17 | Requirements 13.2 requires separate on/off controls for product analytics and error reporting, but SPEC has no such rule. | Added as two `Pulse.init` flags. They are cheap, they protect privacy, and without them host apps cannot meet their consent obligations. | SDK-11 |
| 18 | "Critical screens may be prefetched", but nothing says where critical screens are listed. | The host lists screen IDs to prefetch in `Pulse.init`. This needs no contract or backend change. | SDK-1, SDK-3 |

### Process and plan

| # | Conflict | Decision | Rule |
|---|---|---|---|
| 19 | The plan says Phases 2 and 3 can overlap, but SPEC §0 and `AGENTS.md` require strictly sequential phases. | Phases are sequential. | AGENTS 1 |
| 20 | Ownership (AGENTS rule 4) conflicts with several tasks. Every agent must write decisions and the devlog, which live in `docs/`. The Contract agent writes a reference in `docs/`. Phase 0 (Backend agent) scaffolds `cms/`, `sdk/` and `apps/`. Phase 5 (CMS agent) builds `sdk/preview_web`. Phases 6 and 7 mix agents. No agent owns `.github/`. | Every agent may add files to `docs/decisions/` and append to `docs/devlog.md`. The Contract agent owns `docs/reference/`. The Backend agent owns `.github/` and may create placeholder scaffolds in Phase 0 only. The SDK agent owns `sdk/preview_web`, and Phase 5 step 2 starts with an SDK sub-step. Mixed phases run one agent at a time in a fixed order. | AGENTS §2 |
| 21 | The plan's risk response "ship a simplified React preview" would break CMS-4 and the acceptance criterion "preview uses Flutter Web". | A React preview may be a temporary stopgap only. M1 is not done until the Flutter Web preview works. | CMS-4 |
| 22 | The plan's cut list allows dropping the periodic update timer and image variants, but SDK-3 requires periodic checks and M-2 requires WebP or JPEG delivery. | The periodic timer cannot be cut, because it costs very little. Image processing can be reduced to one WebP or JPEG variant plus a thumbnail, but original PNG or AVIF files are never delivered. | SDK-3, M-2 |
| 23 | SPEC §9 requires dependency and container scanning in CI, but Phase 0's CI task omits it. | Added to Phase 0. | §9 |
| 24 | SPEC §11 requires an emulator test (render, then offline), but no phase schedules it. | Added to Phase 4, which builds offline support. | §11 |
| 25 | The demo uses a `countdown` component, which is not in C-3. | The demo keeps it as a hypothetical post-M1 component to illustrate `minSdk` and `fallback`. It is labelled as such and is never added to the M1 contract. | C-3 |

## Consequences

- Agents read one consistent set of rules. The original documents stay readable for context, each with a note saying where it is superseded.
- New and changed rule IDs: C-2, C-4, C-5, C-8, C-10, C-11, C-12, C-13, SDK-1, SDK-3, SDK-6, SDK-11, B-4, B-5, B-6, B-10, B-11, B-13, CMS-4, M-2.
- Still open, to be decided in their phase: the update-required response shape (Phase 3), allowed hosts for remote images (Phase 1), and the cache eviction, size limit and update interval (O-07, Phase 4).
