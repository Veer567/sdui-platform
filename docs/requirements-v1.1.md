# Pulse — V1 Requirements Specification (Revised)

Vir · Version 1.1 draft · 8 December 2026

> **Status note (2026-12-11).** This is the product requirements document, kept for context. For building Milestone 1, [`SPEC.md`](SPEC.md) is the source of truth and wins where they disagree. Contradictions were resolved in [decision 0001](decisions/0001-reconcile-planning-documents.md). Main differences: Editors publish to Development only in M1; a release is created in Development and *promoted* unchanged to Production; operational analytics and per-key quotas move out of M1.

## Document control

| Field | Value |
| --- | --- |
| Product | Pulse — server-driven UI platform for Flutter applications |
| Document | V1 Software Requirements Specification |
| Version / status | 1.1 draft — supersedes 1.0 draft; pending review |
| Audience | Product owner, engineering, QA, design, operations |
| Client platform | Flutter |
| Architecture | Next.js CMS, NestJS backend, PostgreSQL, Flutter SDK |

**Status labels**

| Label | Meaning |
| --- | --- |
| Confirmed | Agreed product behaviour or scope decision. |
| Proposed | New in 1.1. Recommended resolution of a gap or contradiction; needs product owner approval. |
| Provisional | Working value (limits, numbers, providers); verify before commitment. |
| Deferred | Outside V1 or outside the stated milestone. |

## Changes from version 1.0

- Added **Delivery milestones** (section 3). V1 is delivered in three milestones; Milestone 1 is a complete, demonstrable product with a reduced tenancy, role and operations scope.
- Added a **Banner** component so the Dismiss action has a valid target. Dialogs are deferred.
- Resolved **navigation ownership**: the SDK calls a host-registered navigation callback; it never pushes routes itself.
- Defined **release composition** and stated that the SDK follows the release named by the manifest, including older releases after rollback.
- Added **host data providers** so List components can render live host-app data.
- Promoted the **JSON wire schema** from an open item to the first implementation deliverable.
- Added sections on **accessibility and localization**, **quality targets**, **loading and error states** and **testing strategy**.
- Clarified **SDK key visibility**, **design token references**, **AVIF delivery** and **CMS preview rendering** (Flutter Web).
- Moved a **simple two-variant A/B test** into Milestone 2.

## 1. Product overview

### 1.1 Summary

Pulse is a server-driven UI (SDUI) platform that lets teams create, publish and update content-driven screens in existing Flutter applications through a web CMS, without a new app release for each content or layout change. A developer integrates the Pulse Flutter SDK and places a Pulse screen widget in the host app. Team members build screens in the CMS. The backend validates, versions and delivers configurations. The SDK validates, caches and renders them. **(Confirmed)**

### 1.2 Core principle

Pulse controls presentation; the host application controls business logic. The host app remains responsible for authentication, navigation, checkout, payments, bookings, transactions, domain data and domain workflows. **(Confirmed)**

### 1.3 Intended customers

- Flutter developers who need remotely manageable screens.
- Product, marketing and content teams managing offers, campaigns, announcements and informational content.
- Teams collaborating across development, editing, review and production publishing.

### 1.4 Terminology

| Term | Definition |
| --- | --- |
| Organization | Tenant representing a developer group or business. |
| Project | Managed Pulse workspace owned by one organization. |
| Application | A host app within a project, such as a customer or staff app. |
| Environment | Development, Staging or Production boundary. |
| Screen | Named, schema-validated component tree rendered by the SDK. |
| Draft | Mutable working copy of a screen. |
| Screen version | Immutable, validated snapshot of one screen. |
| Release | Immutable snapshot listing the exact screen versions for an application. |
| Environment pointer | Reference to the active release of one application environment. |
| Manifest | Response listing the active release ID and its screen IDs and versions. |
| SDK key | Public identifier selecting an application environment. Not a secret. |
| Host action | Named callback registered by the host app and invoked from Pulse UI. |
| Navigation callback | Host-registered function the SDK calls to open another Pulse screen. |
| Data provider | Named, host-registered function that supplies items for a List. |
| Design token | Named colour, typography or spacing value shared across a project. |

## 2. Goals, non-goals and boundaries

### 2.1 V1 goals

- Create and manage content-driven screens through a web CMS with visual and JSON editing.
- Render remotely managed screens in Flutter from a defined component set.
- Support drafts, immutable versions and releases, promotion and rollback.
- Render previously downloaded screens offline from a last-known-good cache.
- Handle SDK and schema compatibility safely across app versions.
- Provide privacy-conscious operational and product analytics.
- Provide a secure, maintainable foundation with Docker-based local development.
- Grow to multi-tenant team collaboration (Milestone 2) and commercial operation (Milestone 3).

### 2.2 Non-goals

- Replacing native development, host navigation or business logic.
- A general-purpose website builder or visual programming system.
- Executing remote code, scripts, JavaScript or downloaded Dart.
- Making every Flutter widget remotely configurable.
- Guaranteeing offline availability of never-downloaded screens.

### 2.3 Supported screen use cases

Home and landing sections; offers, promotions and campaigns; announcements and banners; product or service showcases; onboarding and informational screens; help, FAQ and support content; lists of host-provided items such as events or products.

## 3. Delivery milestones (Proposed)

V1 is delivered in three milestones. Each milestone ends with a working, demonstrable system. Requirements in later sections state their milestone where it is not Milestone 1.

| Capability | M1 | M2 | M3 |
| --- | --- | --- | --- |
| Flutter SDK: rendering, actions, data providers, cache, compatibility | ✓ |  |  |
| Shared JSON contract and validation | ✓ |  |  |
| CMS: screens, JSON editor, basic visual editor, Flutter Web preview | ✓ |  |  |
| Drafts, immutable versions and releases, rollback | ✓ |  |  |
| Environments | Dev + Prod | + Staging, promotion |  |
| Tenancy | One seeded organization and project; multiple applications | Multiple organizations and projects, invitations |  |
| Roles | Admin, Editor | Full role model |  |
| Image upload and optimization | ✓ | Media library search and organization |  |
| Analytics | Screen views and clicks; SDK error reporting | Dashboards, pseudonymous user IDs |  |
| Approval-based Production publishing |  | ✓ |  |
| Simple two-variant A/B test |  | ✓ |  |
| Drag-and-drop refinement, templates |  | ✓ |  |
| Audit history | Publish and rollback log | Full security audit history |  |
| Billing, plans, usage limits |  |  | ✓ |
| Backups with tested restore, alerting, recovery targets | Basic backups |  | ✓ |
| Guided onboarding |  |  | ✓ |

**Milestone 1 definition:** a developer can integrate the SDK into a real Flutter app, an editor can build a screen in the CMS, publish it to Development, verify it on a device, publish to Production and roll back, with offline caching and safe handling of old app versions.

## 4. Actors and permissions

### 4.1 Milestone 1 roles

| Role | Responsibilities |
| --- | --- |
| Admin | Manages applications, environments and SDK keys; publishes; rolls back Production. |
| Editor | Creates and edits screens, drafts and media; publishes to Development; publishes to Production if project policy allows; cannot roll back Production. |
| Flutter SDK | Fetches manifests and screens, renders, caches and uploads permitted events. |

### 4.2 Full role model (Milestone 2)

Organization Owner, Organization Admin, Organization Member, Project Admin, Developer, Editor and Viewer, as defined in version 1.0. Access rules carry over unchanged: users may belong to several organizations; a project has one owning organization; organization membership does not grant project access; project access is explicit and role-based; invitations are individual email invitations with a role. The action-by-action permission matrix must be completed before Milestone 2 implementation (open item O-05).

By default only Organization Owners and Project Admins can roll back Production. **(Confirmed)**

## 5. Architecture and technology

### 5.1 Logical architecture

Team members → Next.js CMS → NestJS REST API → PostgreSQL. Flutter host app + Pulse SDK → REST API for manifest and screen delivery. CMS media upload → object storage → CDN → SDK media cache.

### 5.2 Technology direction

| Layer | Choice |
| --- | --- |
| Web CMS | Next.js + TypeScript |
| Backend | NestJS + TypeScript, feature-based modular monolith |
| Shared contract | One TypeScript package holding JSON Schema definitions, used by CMS and backend; Dart models generated for the SDK **(Proposed)** |
| Database | PostgreSQL, normalized relational model |
| Authentication | Better Auth |
| Mobile SDK | Flutter + Dart |
| SDK cache | SQLite for metadata and JSON; filesystem for media |
| API | REST |
| Media | Cloudflare R2 with CDN; S3-compatible local storage (such as MinIO) for development **(Proposed)** |
| CMS preview | SDK renderer compiled to Flutter Web, embedded in the CMS **(Proposed)** |
| Packaging | Docker; Docker Compose for local development |

### 5.3 Architectural requirements

- CMS, backend and SDK share one formal screen contract; there is no second hand-written copy.
- Backend validates every configuration before versioning or publishing.
- Authorization and data access enforce tenant and project boundaries from Milestone 1, even with one seeded tenant.
- Configuration and secrets stay outside source code.
- Hosting: managed first, Docker portable from the start, self-hosting later. Vercel, Render, Neon and Cloudflare R2 are candidates only (O-10).

## 6. Organizations, projects, applications and environments

- Milestone 1 ships with one seeded organization and project. The data model and authorization checks still include organization and project IDs so Milestone 2 adds behaviour, not schema rewrites. **(Proposed)**
- A project may contain several applications. Each application has its own screens, releases, SDK keys, environments and analytics boundary.
- Media, design tokens and (from Milestone 2) templates are shared across applications in a project.
- Each application has independent environments: Development and Production in Milestone 1; Staging added in Milestone 2.
- Each application environment has its own SDK key. A change to one application or environment never affects another.

## 7. Authentication and authorization

- CMS users authenticate with Better Auth. Better Auth owns authentication tables; Pulse owns organization, project, application and authorization records.
- The backend authorizes every protected operation; hidden CMS controls are not authorization.
- Authorization considers organization membership, project membership, role and resource ownership.
- Cross-tenant access is covered by automated tests (section 18).
- PostgreSQL Row-Level Security is recommended as defence in depth from Milestone 2. With pooled connections, tenant context must be transaction-scoped and always cleared.
- Invitations (Milestone 2): expiry, acceptance, revocation and notification behaviour are defined before implementation. An invitation grants no more than its project and role.

## 8. Flutter SDK requirements

### 8.1 Integration

- Installed with standard Flutter tooling (`flutter pub add`).
- Initialized with an application environment SDK key and documented configuration.
- Exposes a `PulseScreen` widget that can be placed anywhere in the host widget tree.
- Host registers: host actions, a navigation callback, data providers, and optional loading and error widget builders.

### 8.2 Navigation (Proposed)

The SDK never pushes routes. When a Navigate action fires, the SDK calls the host's navigation callback with the target screen ID and optional parameters. The host decides how to present it (push a route containing a `PulseScreen`, open a sheet, switch a tab). If no callback is registered, the action is ignored and reported as a diagnostic.

### 8.3 Content retrieval

- The SDK fetches the manifest first. Individual screens are fetched on demand; critical screens may be prefetched.
- Requests use ETags or equivalent conditional requests.
- Update checks run at launch, on return to foreground, and periodically while running (interval Provisional, O-07).

### 8.4 Rendering and validation

- Only components and actions in the SDK registry are rendered.
- Downloaded configuration is validated before rendering and before it replaces cached content.
- Unknown components and actions fail safely: the component is skipped or its declared fallback is used. The host app never crashes.
- Diagnostics (validation failures, unknown types, missing providers) are exposed to the host through a callback.

### 8.5 Loading and error states (Proposed)

`PulseScreen` shows a host-supplied loading widget while no renderable content exists, and a host-supplied error widget when the screen cannot be fetched and nothing is cached. The SDK provides simple defaults.

### 8.6 Cache and offline

- Manifest, screen JSON, versions and metadata persist in SQLite; media files persist in the filesystem.
- Previously downloaded screens render offline while cached content is valid. Never-downloaded screens are not guaranteed offline.
- A failed or invalid download never replaces the last-known-good version.
- Eviction, size limits and expiry are open (O-07).

### 8.7 Following releases and rollback (Proposed)

The SDK renders the release named in the latest valid manifest, identified by release ID. It never decides by comparing version numbers. After a rollback the manifest names an older release, and the SDK switches to it.

### 8.8 Compatibility

- Every configuration declares a schema version. Every component and action declares the minimum SDK version that supports it.
- When serving a screen, the backend compares the SDK version sent by the client with these minimums. It removes unsupported components or substitutes their declared fallbacks; if a screen cannot be served safely, it returns a controlled update-required response.
- The SDK keeps its last-known-good cache when it receives incompatible content.
- Published releases are immutable and never silently migrated.

### 8.9 SDK key lifecycle

SDK keys are public identifiers: extractable from distributed apps, not secrets, not user identities and not proof of a trusted device.

- Separate keys per application environment.
- Rotation and revocation, with an overlap period during rotation.
- Keys are visible to authorized roles in the CMS at any time, masked by default with a reveal control. **(Proposed — replaces “show only at creation”, which suits secrets, not public identifiers.)**
- Rate limits and environment restrictions apply per key.
- Future hardening: Play Integrity, App Attest and authenticated SDK requests for personalized content.

## 9. Screen contract, components and data

### 9.1 Contract rules

- A screen is a schema-validated component tree, not unrestricted JSON or an executable language.
- Each component has a type, a stable ID and validated properties. Children are allowed only where the schema defines them.
- Layout, style and actions use defined contract fields only.
- Every configuration declares a schema version.
- Maximum nesting depth and payload size apply (section 15).
- The complete field-level schema is the first implementation deliverable. **(Proposed — was open item O-06.)**

### 9.2 Components

| Component | Purpose | Milestone |
| --- | --- | --- |
| Text | Text with supported typography and alignment | M1 |
| Image | Managed or permitted remote image | M1 |
| Button | Triggers one validated action | M1 |
| Card | Groups content on a visual surface | M1 |
| Column / Row | Vertical / horizontal arrangement of children | M1 |
| Container | Spacing, background and decoration | M1 |
| List | Repeated items, static or from a data provider | M1 |
| Divider | Visual separation | M1 |
| Banner | Highlighted message with optional image, action and dismiss control **(Proposed)** | M1 |
| Dialog | Modal content | Deferred |

### 9.3 Actions

| Action | Behaviour |
| --- | --- |
| Navigate | Calls the host navigation callback with a target screen ID (section 8.2). |
| External URL | Opens a validated URL (http/https only) using platform behaviour. |
| Host action | Invokes a named callback registered by the host, with validated parameters. |
| Dismiss | Hides a dismissible Banner. Dismissal is remembered on the device for that banner ID. |

### 9.4 Data providers (Proposed)

A List renders either static items authored in the CMS or items from a host data provider.

- The host registers named providers, for example `todays_events`, returning a list of key-value items.
- The List declares the provider name and an item template: a component subtree whose properties may reference item fields with a binding syntax such as `{{item.title}}`.
- Bindings are plain field lookups only; no expressions or logic.
- If the provider is missing, fails or returns nothing, the List shows its configured empty state and reports a diagnostic.
- Pulse never fetches domain data itself; this preserves the core principle in 1.2.

### 9.5 Design tokens

Components reference colours, typography and spacing by token name (for example `color.primary`, `space.md`). Tokens are defined per project, delivered with the manifest and resolved by the SDK. Literal values are allowed only where the schema permits them.

### 9.6 Validation

- The CMS visual and JSON editors validate against the same shared schema.
- The backend validates before versioning and publishing.
- The SDK validates downloaded data against its own supported schema and capabilities.
- Unsupported fields, components and actions are rejected or handled by the compatibility rules in 8.8.

### 9.7 Illustrative example

```json
{
  "schemaVersion": 1,
  "screenId": "home",
  "root": {
    "id": "root", "type": "column",
    "children": [
      { "id": "fest", "type": "banner", "minSdk": "1.0.0",
        "props": { "title": "Tech Fest 2027", "dismissible": true },
        "action": { "type": "navigate", "screenId": "tech-fest" } },
      { "id": "today", "type": "list",
        "props": { "provider": "todays_events", "emptyText": "No events today" },
        "itemTemplate": { "id": "event-card", "type": "card", "children": [
          { "id": "event-title", "type": "text", "props": { "value": "{{item.title}}" } } ] } }
    ]
  }
}
```

This example is illustrative only; the schema deliverable defines exact fields.

## 10. CMS requirements

### 10.1 Modules

- **M1:** sign-in; application and environment management; SDK keys; screen list, creation and status; JSON editor; basic visual editor; design tokens; image upload; preview; drafts, releases and rollback; basic analytics; publish history.
- **M2:** organization, project, invitation and role management; Staging and promotion; approval workflow; media library search and organization; templates; drag-and-drop refinement; A/B test setup; full audit history.
- **M3:** plan and usage visibility; onboarding flow; documentation and support entry points.

### 10.2 Visual editor

| Area | Responsibilities |
| --- | --- |
| Left panel | Component library and screen component tree |
| Centre panel | Phone-sized preview |
| Right panel | Properties form generated from the component's schema |
| Toolbar | Save, undo, preview, publish |

- Users can add, remove, select, nest and reorder components. In M1, reordering may use move-up and move-down controls; drag-and-drop arrives in M2.
- Visual and JSON editors stay synchronized through the shared contract.
- Schema errors show actionable messages pointing to the component and field.

### 10.3 Preview

- The CMS preview runs the SDK renderer compiled for Flutter Web, so authoring preview and device rendering share code. **(Proposed)**
- Preview shows the selected application and environment, and uses sample data for data-provider Lists.
- A real device remains the final authority; editors can open a draft on a device in Development.
- Saving a draft never publishes it, and drafts never change published versions.

## 11. Publishing and releases

### 11.1 Objects

Draft (mutable), screen version (immutable), release (immutable snapshot of exact screen versions), environment pointer (active release per application environment).

### 11.2 Release composition (Proposed)

- When publishing, the editor selects which screens' drafts to include. Each selected draft is validated and becomes a new screen version.
- Every screen not selected carries over the version from the target environment's current active release.
- The release records all screen versions, creator, time and an optional note.
- A release is published only if every included screen validates.

### 11.3 Publishing, promotion and rollback

- Each environment has an independent active-release pointer.
- Editing after publication creates a new draft and version; published versions never change.
- **M1:** publish to Development, verify on device, then publish the same release to Production.
- **M2:** Development → Staging → Production promotion of the same immutable release; projects choose direct or approval-based Production publishing. Approval applies at the moment a release is promoted to Production.
- Rollback moves the environment pointer to a previous release; nothing is deleted or overwritten.
- Only Admins (M1) or Owners and Project Admins (M2) can roll back Production.
- Offline devices keep their last-known-good content.

## 12. Media management

- Upload flow: the CMS requests authorization; the backend checks permissions and issues a short-lived signed upload URL; the CMS uploads directly to object storage; the object is validated and processed; metadata is stored in PostgreSQL; delivery is through the CDN; the SDK caches files locally.
- Binary files are never stored in PostgreSQL.
- M1: image upload, validation, resizing, compression and thumbnails. M2: library search and organization.
- Accepted uploads (Provisional, O-01): JPEG, PNG, WebP and AVIF, 10 MB, 4096 × 4096.
- Delivered formats: WebP or JPEG. AVIF uploads are converted, because AVIF decoding is not reliably available in Flutter on all platforms. **(Proposed)**
- Video transcoding is deferred; external video links may be supported later.

## 13. Analytics, privacy and audit

### 13.1 Analytics

- **Operational (M1):** screen download success and failure, API latency, cache hit rate, SDK validation and rendering errors.
- **Product:** screen views and button clicks (M1); dashboards and engagement views (M2).
- Scoped to the correct application and environment.

### 13.2 Privacy

- Anonymous by default. From M2, host apps may supply an app-scoped pseudonymous user ID.
- Never collect names, email addresses or phone numbers as analytics identifiers.
- Product analytics and essential error reporting have separate on/off controls.
- Host apps remain responsible for consent and legal obligations.

### 13.3 Event delivery and retention

- Events queue locally, persist across restarts and upload in batches with retry.
- Stable event IDs prevent duplicate processing.
- Raw event retention: 90 days. Aggregated retention: 24 months (Provisional, O-02).

### 13.4 Audit history

- **M1:** a publish history recording who published or rolled back which release, where and when.
- **M2:** protected, append-only audit records for organization, membership, key, permission and publishing actions, restricted to authorized roles. Full SDK keys and credentials never appear in records.

### 13.5 Data ownership

Customers own their content, configurations and media. Export, deletion and retention procedures are defined before M3. Backup deletion is not promised beyond what the backup lifecycle supports.

## 14. Accessibility and localization (Proposed)

### 14.1 Accessibility

- Every interactive component and Image accepts a semantic label; Images without one are treated as decorative.
- Text respects the device text-scale setting; layouts must not clip at large scales.
- Buttons and tappable areas meet a minimum touch target of 48 × 48 logical pixels.
- The CMS warns about missing labels and low colour contrast between token pairs.

### 14.2 Localization

- M1: each screen has one default locale.
- The schema reserves a localized-text shape (a map of locale codes to strings) so multi-language content can be added in M2 without breaking published releases.

## 15. Quality targets (Provisional)

| Target | Value |
| --- | --- |
| Maximum screen JSON payload | 256 KB |
| Maximum component nesting depth | 12 |
| Maximum components per screen | 300 |
| Render from cache to first frame | under 300 ms on a mid-range Android device |
| Manifest response time (p95, server) | under 200 ms |
| SDK added to release app size | under 1.5 MB |

Values are validated during Milestone 1 and adjusted before being published to customers.

## 16. Security and abuse prevention

- Server-side authorization for all protected operations.
- Separate SDK keys per application environment, with rotation and revocation.
- Rate limits, per-key quotas, payload size and depth limits.
- Schema validation of screen JSON and action parameters; URLs restricted to http and https.
- No backend secrets in the SDK.
- Short-lived signed upload URLs with type and size constraints.
- Dependency and container vulnerability scanning in CI.
- Public SDK keys never grant CMS access or prove user identity; misuse is limited by restrictions, quotas, monitoring and revocation.

## 17. Reliability, operations and deployment

- Docker from the start; Docker Compose for local development; CI/CD for build, test and deploy.
- Environment-specific configuration and secrets; production data and secrets never used locally.
- **M1:** health checks, centralized logs, error tracking and daily database backups.
- **M3:** tested restore procedure, critical alerts, point-in-time recovery where affordable, recovery targets (Provisional RPO 24 hours, RTO 8 hours; not an SLA, O-04).
- Deployments trace to versioned builds and can be rolled back.

## 18. Testing strategy (Proposed)

| Layer | Tests |
| --- | --- |
| Contract | Valid and invalid fixture screens checked by the TypeScript validator and the Dart validator; both must agree. |
| SDK | Unit tests for parsing, registry, actions, bindings and compatibility; golden tests for every component; cache and last-known-good tests. |
| Backend | Unit and integration tests for releases, rollback, compatibility filtering and validation; tenant isolation tests. |
| CMS | Component tests for editors; end-to-end test of create, publish and rollback. |
| End to end | Example app on an emulator renders a published screen, then works offline. |

## 19. Billing and usage visibility (Milestone 3)

Hybrid model: free tier plus paid monthly plans with included usage. Usage dimensions: projects and applications, screen deliveries, analytics events, media storage and bandwidth, team members. The CMS shows plan and usage and warns before limits; limits never cause an unexpected hard stop in Production apps. Plan names, prices, quotas, provider (Razorpay is a candidate) and enforcement are open (O-03, O-09).

## 20. Onboarding, documentation and support

- **M1:** README, Docker setup guide, SDK integration guide, component and action reference, example app.
- **M3:** guided onboarding (sign up, create organization, project and application, get a Development key, integrate SDK, publish first screen), documentation portal, email support. GitHub issues for SDK bugs.

## 21. User journeys

**Integrate the SDK:** add the package; initialize with the Development key; register navigation callback, host actions and data providers; place `PulseScreen`; the SDK fetches the manifest and screen, validates and renders; later launches render from cache while checking for updates.

**Create and publish a screen:** select application and environment; build the screen in the visual or JSON editor; preview and fix validation errors; save draft; publish selected screens as a release to Development; verify on device; publish the same release to Production.

**Roll back:** an Admin selects a previous Production release and activates it; devices switch on their next update check; offline devices keep last-known-good content.

**Team setup (M2):** create organization and project; add applications; invite members with roles; configure approval policy.

## 22. Exclusions and future scope

| Capability | Status |
| --- | --- |
| Native Android/iOS SDKs; React Native SDK | Deferred |
| Dialog component; animation builder | Deferred |
| Video processing | Deferred |
| Advanced experiments, funnels, cohorts | Deferred |
| Enterprise SSO; complex approval workflows | Deferred |
| Audit exports and alerts | Deferred |
| Automated overage billing | Deferred |
| Supported self-hosted offering | Deferred |
| Device attestation and authenticated SDK | Future hardening |
| Arbitrary remote code or scripting | Excluded |

## 23. Open items

| ID | Item | Current position | Needed by |
| --- | --- | --- | --- |
| O-01 | Image formats and limits | JPEG/PNG/WebP/AVIF upload; 10 MB; 4096 × 4096; WebP/JPEG delivery | M1 |
| O-02 | Aggregated analytics retention | 24 months proposed; raw 90 days | M2 |
| O-03 | Billing provider and pricing | Free + monthly; Razorpay candidate | M3 |
| O-04 | Backup and recovery targets | Daily; RPO 24 h / RTO 8 h proposed | M3 |
| O-05 | Permission matrix | Roles agreed; matrix to write | M2 |
| O-06 | JSON wire schema | Moved into M1 as first deliverable | M1, first |
| O-07 | SDK cache policy and update interval | SQLite + filesystem; eviction, size, expiry, interval open | M1 |
| O-08 | Approval workflow details | Modes agreed; states and notifications open | M2 |
| O-09 | Usage enforcement | Warn before limits | M3 |
| O-10 | Hosting providers | Vercel/Render/Neon/R2 candidates; verify | M1 |
| O-11 | Binding syntax for data providers | Plain field lookup proposed | M1 |
| O-12 | A/B test design | Two variants per screen, hash of pseudonymous ID | M2 |

## 24. Acceptance criteria

### 24.1 Milestone 1

**SDK and rendering**

- A developer integrates the SDK into an existing Flutter app by following the documentation.
- `PulseScreen` works inside an existing widget tree without a Pulse navigation system.
- All M1 components and actions render and behave correctly; golden tests pass.
- A List renders items from a registered data provider and shows its empty state when the provider returns nothing.
- Unknown components or actions are skipped or replaced by fallbacks without crashing.

**Cache, offline and compatibility**

- A previously downloaded screen renders with no network.
- An invalid or failed update does not replace the last-known-good screen.
- Updates are checked at launch and on return to foreground.
- After a Production rollback, devices render the older release on their next check.
- An app reporting an older SDK version receives a screen without unsupported components, or their fallbacks.

**CMS and publishing**

- An editor creates a screen in either editor; both produce the same contract and show schema errors.
- The preview renders using the Flutter Web build of the SDK renderer.
- Publishing creates immutable versions and a release; carry-over rules apply to unselected screens.
- Development and Production have independent active releases; an Admin can roll back Production and an Editor cannot.

**Media, analytics, operations**

- An editor uploads an image; it is stored in object storage, optimized and delivered as WebP or JPEG.
- Screen views and button clicks are recorded with no direct identifiers.
- Local setup works with Docker Compose from the README; deployment has health checks, logs and error tracking.

### 24.2 Milestone 2

Multiple organizations and projects; explicit project access; invitations; full role model with tested permission matrix; cross-tenant isolation tests pass; Staging and promotion without modifying releases; approval-based Production publishing; media library search; two-variant A/B test with stable assignment; full audit history.

### 24.3 Milestone 3

Plan and usage visibility with warnings and no hard stops; guided onboarding; tested restore procedure and critical alerts; documentation portal.

## 25. Risks and assumptions

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Scope exceeds solo capacity | Unfinished product | Milestones; each ends in a working demo |
| Public SDK keys extracted | Abuse, quota exhaustion | Treat as identifiers; limits, monitoring, revocation |
| CMS preview differs from device | Unexpected production UI | Flutter Web renderer in preview; device is final authority |
| Release incompatible with SDK | Rendering failures | Minimum SDK per component, fallbacks, last-known-good |
| Rollback ignored by devices | Bad content stays live | SDK follows manifest release ID, not version order |
| Device offline | Stale content | Persistent cache |
| Tenant authorization defect | Data exposure | Server authorization, isolation tests, RLS in M2 |
| Data provider misuse | Logic creeping into JSON | Bindings limited to field lookup |
| Provider pricing changes | Cost surprise | Docker and PostgreSQL portability |
| Analytics over-collection | Privacy risk | Anonymous defaults, minimization, retention limits |

**Assumptions:** V1 targets Flutter host apps; customers implement their own business logic; native capability changes still need app releases; first retrieval of a screen needs network access; hosting choices are verified before use.

## 26. Review and approval

Approval confirms the product direction, milestone split and Proposed resolutions. It does not approve Provisional limits, pricing, SLAs or provider choices.

| Review role | Name | Decision / date |
| --- | --- | --- |
| Product owner |  |  |
| Engineering reviewer |  |  |
| QA reviewer |  |  |

Next deliverable: the Milestone 1 implementation plan.
