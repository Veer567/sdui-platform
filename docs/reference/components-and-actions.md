# Pulse Milestone 1 — Component, Action, and Token Reference

Authoritative contract reference for Milestone 1 (`schemaVersion: 1`), derived from `docs/SPEC.md` (C-1 to C-13) and `contract/schemas/`.

## 1. Screen Envelope (`screen.schema.json`)

Every screen JSON document has exactly three top-level fields (C-1, C-13):

| Field | Type | Required | Description |
|---|---|---|---|
| `schemaVersion` | `integer` | Yes | Must be `1` for Milestone 1. |
| `screenId` | `string` | Yes | Screen slug (`^[a-z0-9]+(?:-[a-z0-9]+)*$`, 1–128 chars). Must match `screens.slug`. |
| `root` | `Component` | Yes | Root component of the screen tree. |

### Global Limits (C-7)

- **Payload size:** max `262,144` bytes (256 KB UTF-8).
- **Nesting depth:** max `12` (`root` is depth 1; `children`, `fallback`, and `itemTemplate` increment depth by 1).
- **Component count:** max `300` total components per screen (including `root`, `children`, `fallback`, and `itemTemplate` subtrees).
- **ID uniqueness:** every component in the screen MUST have a unique `id` (`^[a-zA-Z0-9][a-zA-Z0-9_-]*$`, 1–128 chars) (C-2).

---

## 2. Common Component Fields (C-2)

| Field | Type | Required | Description |
|---|---|---|---|
| `id` | `string` | Yes | Unique identifier within the screen. Used for analytics, banner dismissal, and error reporting. |
| `type` | `string` | Yes | One of the 10 M1 component types. |
| `props` | `object` | Component-dependent | Component-specific properties. Unknown properties are rejected. |
| `children` | `Component[]` | No | Allowed **only** on `column`, `row`, `container`, and `card`. |
| `action` | `Action` | No | Action triggered on interaction (`dismiss` is valid **only** on `banner`). |
| `minSdk` | `string` | No | Minimum SDK semver (`^\d+\.\d+\.\d+$`) required for this component instance. |
| `fallback` | `Component` | No | Replacement component rendered when the host SDK is below the effective `minSdk` or does not recognize the component/action type. |
| `itemTemplate` | `Component` | `list` only | Required on `list`; forbidden on all other component types. |

---

## 3. Supported Components (C-3)

All M1 components have registry `minSdk: "1.0.0"`.

### `text`
- **Allows `children`:** No
- **Props (required):**
  - `value` (`LocalizedText`, **required**): Text to display; supports `{{item.field}}` inside a `list` `itemTemplate`.
  - `style` (`text.*` token, optional): Typography token reference.
  - `color` (`color.*` token, optional): Text color token reference.
  - `align` (`"left" | "center" | "right"`, optional)
  - `maxLines` (`integer >= 1`, optional)

### `image`
- **Allows `children`:** No
- **Props (required):**
  - `url` (`string`, **required**): `http://` or `https://` URL.
  - `alt` (`LocalizedText`, optional): Accessibility label (SDK-9).
  - `width` (`number > 0`, optional)
  - `height` (`number > 0`, optional)
  - `fit` (`"cover" | "contain" | "fill" | "fitWidth" | "fitHeight"`, optional)
  - `borderRadius` (`number >= 0`, optional)

### `button`
- **Allows `children`:** No
- **Props (required):**
  - `label` (`LocalizedText`, **required**): Button label.
  - `variant` (`"primary" | "secondary" | "outline" | "text"`, optional)
  - `disabled` (`boolean`, optional)
  - `fullWidth` (`boolean`, optional)

### `card`
- **Allows `children`:** Yes
- **Props (optional):**
  - `padding` (`space.*` token, optional)
  - `backgroundColor` (`color.*` token, optional)
  - `borderRadius` (`number >= 0`, optional)
  - `elevation` (`number` `0..24`, optional)

### `column`
- **Allows `children`:** Yes
- **Props (optional):**
  - `spacing` (`space.*` token, optional)
  - `padding` (`space.*` token, optional)
  - `align` (`"start" | "center" | "end" | "stretch"`, optional)
  - `mainAlign` (`"start" | "center" | "end" | "spaceBetween" | "spaceAround" | "spaceEvenly"`, optional)

### `row`
- **Allows `children`:** Yes
- **Props (optional):**
  - `spacing` (`space.*` token, optional)
  - `padding` (`space.*` token, optional)
  - `align` (`"start" | "center" | "end" | "stretch"`, optional)
  - `mainAlign` (`"start" | "center" | "end" | "spaceBetween" | "spaceAround" | "spaceEvenly"`, optional)

### `container`
- **Allows `children`:** Yes
- **Props (optional):**
  - `padding` (`space.*` token, optional)
  - `margin` (`space.*` token, optional)
  - `backgroundColor` (`color.*` token, optional)
  - `borderColor` (`color.*` token, optional)
  - `borderRadius` (`number >= 0`, optional)
  - `width` (`number > 0`, optional)
  - `height` (`number > 0`, optional)

### `list`
- **Allows `children`:** No (uses `itemTemplate`, **required**)
- **Props (required):**
  - `provider` (`string`, `^[a-zA-Z0-9_.-]+$`): Host data provider name.
  - `items` (`object[]`): Array of flat key-value objects (`string | number | boolean | null`).
  - **Mutual exclusivity (C-5):** `props.provider` and `props.items` are mutually exclusive; exactly one must be provided.
  - `emptyText` (`LocalizedText`, optional): Shown when there are no items.
  - `spacing` (`space.*` token, optional)
- **Data bindings (C-5, C-9):** Plain lookups written `{{item.field}}` (`^item\.[a-zA-Z0-9_]+$`). Expressions and logic are rejected.

### `divider`
- **Allows `children`:** No
- **Props (optional):**
  - `color` (`color.*` token, optional)
  - `thickness` (`number > 0, <= 16`, optional)
  - `spacing` (`space.*` token, optional)

### `banner`
- **Allows `children`:** No
- **Props (required):**
  - `title` (`LocalizedText`, **required**)
  - `message` (`LocalizedText`, optional)
  - `variant` (`"info" | "warning" | "success" | "error"`, optional)
  - `dismissible` (`boolean`, optional): Shows a close control that performs `dismiss` (C-4, SDK-10).

---

## 4. Supported Actions (C-4)

All M1 actions have registry `minSdk: "1.0.0"`.

| Action `type` | Parameters | Restrictions |
|---|---|---|
| `navigate` | `screenId` (slug, **required**), `params` (flat `string \| number \| boolean` map, optional) | Host handles navigation via callback (SDK-2). |
| `external_url` | `url` (`http://` or `https://`, **required**) | Other schemes (`javascript:`, `data:`, `file:`, etc.) are fatal errors. |
| `host_action` | `name` (`^[a-zA-Z0-9_.-]+$`, **required**), `params` (flat `string \| number \| boolean` map, optional) | Dispatched to registered host action handler. |
| `dismiss` | *(none)* | Valid **only** on `banner`. Fatal error on any other component. |

---

## 5. Design Tokens (`tokens.schema.json`, C-6)

Components reference tokens by name:
- **Colors:** `color.<name>` (resolved to `#RRGGBB` or `#RRGGBBAA`)
- **Typography:** `text.<name>` (resolved to `{ fontSize, fontWeight?, lineHeight?, fontFamily?, letterSpacing? }`)
- **Spacing:** `space.<name>` (resolved to non-negative number in logical pixels)

---

## 6. Localized Text (C-8)

Text fields accept either:
1. A plain `string` (written by the M1 CMS), or
2. A non-empty map of BCP-47 locale code (`^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$`) to `string`, reserved for Milestone 2.

---

## 7. Minimum SDK Compatibility & Fallback Behaviour (C-11, C-12, SDK-6)

- **Effective minimum SDK:** `max(componentType.minSdk, actionType?.minSdk, component.minSdk)`.
- If either the component `type` or its `action.type` is unknown, or if the host SDK version is lower than the effective minimum SDK:
  - The component is unsupported.
  - The backend (B-9) or SDK (SDK-6) substitutes `component.fallback` if present, or skips/omits the component.
- **Validation severity (C-12):**
  - **Fatal:** bad envelope, missing `id`/`type`, duplicate `id`, disallowed `children`/`itemTemplate`, bad action params, `dismiss` on non-banner, disallowed URL scheme, expression in `{{...}}`, or limits exceeded (> 256 KB, depth > 12, count > 300). Screen is rejected.
  - **Non-fatal:** unknown component `type` or unknown action `type`. Still marks fixtures invalid under C-10, while allowing devices to skip/fallback safely.
