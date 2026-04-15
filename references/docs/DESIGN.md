# DESIGN.md — genieos

> **Audience:** Claude coding agents and human engineers building the genieos application.
> This document is the authoritative source of truth for UI/UX decisions, design tokens, component patterns, and interaction flows. Always consult this file before creating or modifying any frontend code.

---

## 1. Product Overview

genieos is a "Decision and Skill Server" — an infrastructure-grade control plane for AI agent fleets. It stores Architectural Decision Records (ADRs), certified workflow Skills, and enforces governance policies in real time via the Model Context Protocol (MCP).

**Primary users:**

| Persona         | Role       | Primary need                                   |
| --------------- | ---------- | ---------------------------------------------- |
| Lead Developer  | Curator    | Review, certify, and govern ADRs and Skills    |
| DevOps Engineer | Controller | Configure agent RBAC and policy constraints    |
| AI Agent        | Consumer   | Low-latency, structured JSON responses via MCP |

The dashboard UI serves the Lead Developer and DevOps Engineer. Agents never interact with the UI directly.

---

## 2. Design Principles

1. **Data density over decoration.** The audience is engineers. Maximize information per pixel; eliminate chrome that doesn't carry meaning.
2. **Color encodes state, never sequence.** Green = healthy/accepted/safe. Amber = warning/proposed/review. Red = danger/blocked/destructive/denied. Gray = neutral/deprecated/muted. Never use these colors decoratively.
3. **Monospace for machine data.** Agent IDs, ADR IDs, skill names, latency values, timestamps, and version strings always use the mono font. Human-readable labels use the sans font.
4. **Conflict surfacing is the core interaction.** Policy conflicts and governance violations must be the most visually prominent non-primary elements on any screen where they exist. Never hide them in a drawer or collapse by default.
5. **Live preview alongside forms.** Any form that creates or edits an ADR or Skill must show a live read-only preview of the resulting record as the agent will receive it. This is not optional.
6. **Every canvas edge is a runtime contract.** The Governance Canvas is not a diagram tool. Drawing an edge between a Decision node and a Skill node creates an enforcement rule in the Rust graph engine. Visual design decisions must reinforce this — edges look load-bearing, not decorative.

---

## 3. Design Tokens

### 3.1 Color palette

All colors are defined as CSS custom properties on `:root`. Use only these values — never hardcode hex colors outside of this definition block.

```css
:root {
  /* Surfaces */
  --bg-page: #f0efed; /* outer page background */
  --bg-primary: #ffffff; /* panels, cards, sidebar */
  --bg-secondary: #f5f5f4; /* metric cards, table headers, hover states */

  /* Text */
  --text-primary: #1a1a18;
  --text-secondary: #57534e;
  --text-tertiary: #a8a29e;

  /* Borders */
  --border-subtle: rgba(15, 14, 12, 0.1); /* default panel/card border */
  --border-mid: rgba(15, 14, 12, 0.2); /* input borders, dividers */
  --border-strong: rgba(15, 14, 12, 0.35); /* focus states */

  /* Semantic: green (healthy, accepted, certified, safe, followed) */
  --green-50: #eaf3de;
  --green-400: #639922;
  --green-600: #3b6d11;
  --green-800: #27500a;

  /* Semantic: amber (proposed, in-review, warning, flagged) */
  --amber-50: #faeeda;
  --amber-400: #ba7517;
  --amber-600: #854f0b;
  --amber-800: #633806;

  /* Semantic: red (destructive, blocked, denied, conflict) */
  --red-50: #fcebeb;
  --red-400: #e24b4a;
  --red-600: #a32d2d;
  --red-800: #791f1f;

  /* Semantic: blue (informational, agent visibility notices) */
  --blue-50: #e6f1fb;
  --blue-600: #185fa5;
  --blue-800: #0c447c;

  /* Semantic: live/active dot */
  --live-green: #3b6d11;

  /* Canvas: edge type colors (Section 9) */
  --edge-precondition: #ba7517; /* amber-400 — solid 2px */
  --edge-constraint: #888780; /* gray-400  — dashed 1.5px */
  --edge-audit: #185fa5; /* blue-600  — dotted 1px */
  --edge-approval: #a32d2d; /* red-600   — double solid 2px */
  --edge-dataflow: #b4b2a9; /* gray-200  — plain 1px, Reactor arg edges */
  --edge-compensation: #e24b4a; /* red-400   — dashed, overlay mode only */

  /* Canvas: node port colors */
  --port-governance: #ba7517; /* amber — the special square governance port */
  --port-argument: #888780; /* gray  — standard argument input ports */
  --port-output: #888780; /* gray  — output port */
}
```

**Rule:** When text appears on a colored background (badge, pill, conflict box), use the 800-stop text on the 50-stop background. Never use `--text-primary` (black) on a colored fill — it will fail dark mode and violate the ramp system.

### 3.2 Typography

```css
:root {
  --font-sans: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
  --font-mono: "SF Mono", "Fira Code", "Cascadia Code", monospace;
}
```

**Font size scale:**

| Use                          | Size    | Weight | Font |
| ---------------------------- | ------- | ------ | ---- |
| Page section title           | 14px    | 500    | sans |
| Panel / card title           | 13px    | 500    | sans |
| Body / field value           | 13px    | 400    | sans |
| Form label                   | 12px    | 500    | sans |
| Secondary body               | 12px    | 400    | sans |
| Hint / helper text           | 11px    | 400    | sans |
| Meta / badge / timestamp     | 11px    | 400    | sans |
| Mono: IDs, versions, latency | 11–12px | 400    | mono |
| Step label (active)          | 12px    | 500    | sans |
| Nav item (active)            | 13px    | 500    | sans |

Never use font-weight 600 or 700. Maximum weight is 500.

### 3.3 Spacing

| Token          | Value                            | Use                                  |
| -------------- | -------------------------------- | ------------------------------------ |
| `--r-md`       | 8px                              | inputs, buttons, filter pills, tags  |
| `--r-lg`       | 12px                             | panels, cards                        |
| `--r-pill`     | 99px                             | badge pills, tag pills, status pills |
| Page padding   | 24px                             | body scroll area outer padding       |
| Panel internal | 16–20px                          | card body, panel header              |
| Row internal   | 9–10px vertical, 16px horizontal | table rows, list rows                |
| Component gap  | 12–16px                          | between cards in the same section    |
| Section gap    | 14–16px                          | between major panels                 |

### 3.4 Borders

All borders are `0.5px solid`. The only exception is the active nav indicator (2px left border) and the step-number ring on the active step (1.5px).

```css
/* Standard */
border: 0.5px solid var(--border-subtle);

/* Inputs (resting) */
border: 0.5px solid var(--border-mid);

/* Inputs (focus) */
border: 0.5px solid var(--border-strong);
box-shadow: 0 0 0 3px rgba(15, 14, 12, 0.06);

/* Featured item highlight (e.g. conflict row) — only exception to 0.5px */
border-left: 2px solid var(--amber-600);
```

---

## 4. Layout Architecture

### 4.1 Shell

Every page uses a fixed two-column shell:

```
┌──────────────┬──────────────────────────────────────────────┐
│   Sidebar    │                   Main                       │
│   192px      │   flex: 1                                    │
│   fixed      │                                              │
│              │  ┌──────────────────────────────────────┐   │
│              │  │  Topbar  48px                        │   │
│              │  ├──────────────────────────────────────┤   │
│              │  │  [Optional: Step bar 52px]           │   │
│              │  │  [Optional: Alert bar ~40px]         │   │
│              │  ├──────────────────────────────────────┤   │
│              │  │                                      │   │
│              │  │  Scrollable body  (padding: 24px)    │   │
│              │  │                                      │   │
│              │  ├──────────────────────────────────────┤   │
│              │  │  [Optional: Footer bar ~52px]        │   │
│              │  └──────────────────────────────────────┘   │
└──────────────┴──────────────────────────────────────────────┘
```

The shell uses `display: flex; height: 100vh; overflow: hidden`. The scrollable body is `overflow-y: auto`. Never place `overflow` on the sidebar or main shell.

### 4.2 Sidebar (192px)

Structure from top to bottom:

1. **Logo** — "Gen" in `--text-primary`, "eos" in `--text-secondary`. Font size 15px, weight 500. Bottom border.
2. **Nav section labels** — 11px, uppercase, `--text-tertiary`, letter-spacing 0.06em. Padding: 14px top, 6px bottom.
3. **Nav items** — 7px vertical, 16px horizontal padding. Icon (14×14px, SVG, opacity 0.5) + label. Active state: `--bg-secondary` background, `--text-primary` color, weight 500, 2px left border in `--text-primary`.

   Full nav item list (in order):

   **Workspace section:**
   - Overview → `/`
   - Decisions → `/decisions`
   - Skills → `/skills`
   - Graph → `/graph` _(the Governance Canvas — primary governance authoring interface)_
   - Agents → `/agents`
   - Audit log → `/audit`

   **Settings section:**
   - Settings → `/settings`

   The Graph item uses a node-and-edge SVG icon (two circles connected by a line, 14×14px stroke). When the canvas has `pending_enforcement` edges (proposed ADRs with drawn but inactive edges), a small amber dot badge (6px) appears overlaid on the top-right of the Graph nav icon — a persistent signal that governance rules are awaiting ADR acceptance.

4. **Footer** — `margin-top: auto` pushes to bottom. Live status dot + agent count + version string. 11px, `--text-tertiary`.

Nav icons are inline SVG only — no icon fonts, no emoji. Stroke-based icons at 1.2px stroke-width.

### 4.3 Topbar (48px)

Always present. Contains:

- **Left:** breadcrumb (`Section › Current page`) — tertiary color for ancestors, primary + weight 500 for current.
- **Right:** contextual action buttons (max 2–3). Ghost button for secondary actions, default outlined for tertiary, primary (filled) for the main CTA.

### 4.4 Alert bars

Displayed immediately below the topbar (or step bar). Only shown when there is active content.

**Conflict alert bar** — `--red-50` background, `--red-600` border-bottom, 8px vertical padding. Structure: red circle icon (14px) + bold label + message text + dismiss button pushed right with `margin-left: auto`.

Never stack more than one alert bar. If multiple conflicts exist, combine them into one bar with a "View all" link.

### 4.5 Step bar (52px, forms only)

Shown on multi-step workflows (e.g. New ADR, New Skill). Positioned below the topbar. Steps laid out in a flex row with connector lines (`::after` pseudo-element, 0.5px, `--border-mid`).

Step states:

| State   | Ring        | Background       | Border                 | Text                  |
| ------- | ----------- | ---------------- | ---------------------- | --------------------- |
| Pending | 20px circle | transparent      | `--border-mid` 0.5px   | `--text-tertiary`     |
| Active  | 20px circle | `--bg-primary`   | `--text-primary` 1.5px | `--text-primary`      |
| Done    | 20px circle | `--text-primary` | `--text-primary`       | white (checkmark SVG) |

### 4.6 Footer bar (52px, forms only)

Pinned to bottom of main. `--bg-primary`, `--border-subtle` top border. Left side: step indicator ("Step 2 of 4 — Decision & rationale"). Right side: Back (ghost) + Save draft (outlined) + Continue (primary).

### 4.7 Body grid

The scrollable body uses one of three layouts depending on the page:

**Overview / dashboard** — single column of full-width panels stacked vertically with 14–16px gaps.

**Detail / form pages** — two-column split:

- Left: form column (`flex: 1`)
- Right: preview / context column (fixed 288px wide)
- Gap: 20px

**Stat row** — 4-column grid above the main panels on the overview page. Uses `grid-template-columns: repeat(4, minmax(0, 1fr))` with 10px gap.

---

## 5. Components

### 5.1 Stat card

Used in groups of 4 on the overview. Metric cards — no border, secondary background.

```html
<div class="stat-card">
  <div class="stat-label">Active agents</div>
  <div class="stat-value">4</div>
  <div class="stat-sub">1 blocked · RBAC enforced</div>
</div>
```

```css
.stat-card {
  background: var(--bg-secondary);
  border-radius: var(--r-md);
  padding: 14px 16px;
}
.stat-label {
  font-size: 11px;
  color: var(--text-secondary);
  margin-bottom: 6px;
}
.stat-value {
  font-size: 22px;
  font-weight: 500;
  line-height: 1;
  margin-bottom: 4px;
}
.stat-sub {
  font-size: 11px;
  color: var(--text-tertiary);
}
```

### 5.2 Panel

The main content container. White background, subtle border, `--r-lg` radius.

```css
.panel {
  background: var(--bg-primary);
  border: 0.5px solid var(--border-subtle);
  border-radius: var(--r-lg);
  overflow: hidden;
}
.panel-header {
  padding: 12px 16px;
  border-bottom: 0.5px solid var(--border-subtle);
  display: flex;
  align-items: center;
  justify-content: space-between;
}
```

### 5.3 Badges / pills

All badges use `border-radius: 99px` (pill shape), font-size 10px, padding `2px 7px`.

| Variant                                                    | Background       | Text color        | Use                           |
| ---------------------------------------------------------- | ---------------- | ----------------- | ----------------------------- |
| `accepted` / `certified` / `safe` / `followed` / `success` | `--green-50`     | `--green-800`     | Positive terminal states      |
| `proposed` / `in-review` / `flagged`                       | `--amber-50`     | `--amber-800`     | Intermediate / warning states |
| `deprecated` / `pending`                                   | `--bg-secondary` | `--text-tertiary` | Inactive / unknown states     |
| `destructive` / `denied`                                   | `--red-50`       | `--red-800`       | Dangerous / rejection states  |

Never use more than two badge types on the same row item.

### 5.4 Status dots

Used in agent roster and sidebar footer.

```css
.status-dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
  flex-shrink: 0;
}
.dot-active {
  background: #639922;
} /* --green-400 */
.dot-idle {
  background: var(--border-mid);
}
.dot-blocked {
  background: #e24b4a;
} /* --red-400 */
```

The sidebar footer live dot pulses with a CSS animation:

```css
@keyframes pulse-dot {
  0%,
  100% {
    opacity: 1;
    transform: scale(1);
  }
  50% {
    opacity: 0.5;
    transform: scale(0.7);
  }
}
```

### 5.5 Progress bars (compliance / success rate)

Height 3px, `--border-subtle` track, `--r-md` border-radius on track, no border-radius on fill (the overflow: hidden on the track clips it).

```css
.progress-track {
  height: 3px;
  background: var(--border-subtle);
  border-radius: 2px;
  overflow: hidden;
}
.progress-fill {
  height: 100%;
  background: var(--green-400);
}
.progress-fill.warn {
  background: var(--amber-400);
}
/* Use .warn when value < 94% for compliance, or < 97% for skill success rate */
```

### 5.6 Filter pills

Used above list panels (e.g., decision registry filter row).

```css
.filter-pill {
  font-size: 11px;
  padding: 3px 9px;
  border-radius: 99px;
  border: 0.5px solid var(--border-mid);
  color: var(--text-secondary);
  background: transparent;
}
.filter-pill.active {
  background: var(--text-primary);
  color: var(--bg-primary);
  border-color: var(--text-primary);
}
```

### 5.7 Tag pills (input)

Used in ADR/Skill forms for free-form tag entry. The pill wraps label + remove button.

```html
<div class="tag-input-wrap">
  <div class="tag-pill">
    rust
    <div class="tag-remove">×</div>
  </div>
  <input class="tag-ghost-input" placeholder="Add tag…" />
</div>
```

### 5.8 Buttons

Three variants used throughout:

```css
.btn {
  font-size: 12px;
  padding: 7px 14px;
  border-radius: var(--r-md);
  border: 0.5px solid var(--border-mid);
  background: transparent;
  color: var(--text-primary);
}
.btn.primary {
  background: var(--text-primary);
  color: var(--bg-primary);
  border-color: var(--text-primary);
}
.btn.ghost {
  border-color: transparent;
  color: var(--text-secondary);
}
.btn.danger-outline {
  border-color: var(--red-600);
  color: var(--red-800);
}
.btn.danger-outline:hover {
  background: var(--red-50);
}
```

### 5.9 Conflict checker box

The most important governance UI element. Appears on ADR/Skill creation forms and the overview alert bar.

```css
.conflict-box {
  background: var(--amber-50);
  border: 0.5px solid var(--amber-600);
  border-radius: var(--r-lg);
  padding: 16px 18px;
}
```

Each conflict item inside uses:

- `--font-mono` for the ADR/Skill ID
- Plain text description explaining the nature of the conflict
- A small pill badge: "Review" (amber filled) or "Minor" (amber filled, lighter)
- `rgba(255,255,255,0.55)` background on the item row for legibility

### 5.10 Form fields

All form fields use the same base styles:

```css
input[type="text"],
select,
textarea {
  width: 100%;
  padding: 8px 10px;
  border: 0.5px solid var(--border-mid);
  border-radius: var(--r-md);
  font-family: var(--font-sans);
  font-size: 13px;
  color: var(--text-primary);
  background: var(--bg-primary);
  outline: none;
  appearance: none;
}
input:focus,
select:focus,
textarea:focus {
  border-color: var(--border-strong);
  box-shadow: 0 0 0 3px rgba(15, 14, 12, 0.06);
}
```

Field structure:

```
.field
  .field-label  (12px, weight 500, --text-secondary)
    [.field-req] (required asterisk, --red-text, 11px)
  input / select / textarea
  .field-hint  (11px, --text-tertiary)
```

Select elements use a wrapper div with a CSS triangle `::after` pseudo-element — never use the native dropdown arrow directly.

### 5.11 Audit log table

The only table component in the system. Uses `border-collapse: collapse`.

- `th`: 10px, uppercase, `--text-tertiary`, letter-spacing 0.06em. Background `--bg-secondary`. Bottom border only.
- `td`: 12px, `--text-secondary`. Bottom border.
- Row hover: `--bg-secondary` background on all `td` in row.
- Agent ID column: `--font-mono`, 11px, `--text-primary`.
- Timestamp / target columns: `--font-mono`, 11px, `--text-tertiary`.
- Outcome column: colored text only — no badge pill. Use `--green-600`, `--amber-600`, or `--red-600` directly on the text.
- Latency column: `--font-mono`, 11px, `--text-tertiary`. Use `—` (em dash) for non-applicable rows.

### 5.12 Semantically related ADRs (preview panel)

A compact list showing ADRs with similar embedding distance. Each row: mono ID + title + small progress bar (44px wide) showing similarity score. No percentage label on the bar — the visual alone is sufficient.

Green fill for high similarity (>65%), amber for medium (40–65%).

---

## 6. Page Inventory

### 6.1 Overview (dashboard)

Route: `/`

Layout: stat row → conflict alert (conditional) → two-column body (decision registry + agent roster side by side) → skill library panel → audit log panel.

Key behaviors:

- Conflict alert bar appears only when there are unresolved policy conflicts. It is always dismissed per-session, never persistently.
- Skill library uses a 3-column grid within the panel to reduce vertical scroll.
- Audit log shows the 10 most recent entries. Older entries are paginated, not infinitely scrolled.

### 6.2 Decision registry (list)

Route: `/decisions`

Full-width panel with filter row (All / Accepted / Proposed / Deprecated). Each row: ADR ID (mono) + title + lock icon (if locked) + age + status badge. Clicking a row navigates to the ADR detail view.

Lock icon appears only for `locked: true` ADRs. Locked ADRs cannot be edited or deleted by agents. Human approval required to change lock status.

### 6.3 New ADR (multi-step form)

Route: `/decisions/new`

4-step workflow. Step bar always visible. Live preview panel pinned to the right throughout all steps.

**Step 1 — Basics**
Fields: Title (required), Status (required, default "Proposed"), Module/scope, Tags (tag pill input).

**Step 2 — Decision & rationale** _(shown in mockup)_
Fields: Decision statement (required, textarea, imperative voice), Rationale (required, textarea), Alternatives considered (optional, textarea).
Conflict checker shown below the form — auto-populates based on title + decision text semantic search against existing ADRs. Non-blocking: the user can proceed with acknowledged conflicts.

**Step 3 — Consequences**
Fields: Positive consequences (textarea), Negative consequences / trade-offs (textarea), Links (file paths, module names, or URLs this ADR governs).
Optional: "Lock this decision" toggle with confirmation copy — locking means agents cannot propose decisions that conflict with this one.

**Step 4 — Review & submit**
Read-only summary of all fields. Shows final preview card identical to how agents will see it. Two actions: "Submit for review" (creates ADR in Proposed state, notifies Lead Developer) or "Accept immediately" (only available to users with `senior-architect` role or higher).

### 6.4 ADR detail

Route: `/decisions/:id`

Shows the full ADR record. Status lifecycle buttons at top right (Propose → Accept → Deprecate → Supersede). Supersede triggers a modal asking which ADR supersedes this one.

Linked skills are shown in a secondary panel below the main record.

### 6.5 Skill library (list)

Route: `/skills`

Grid panel (3 columns). Each cell: skill name (mono) + version badge + risk badge + certification badge + progress bar + execution count + success rate.

### 6.6 New Skill

Route: `/skills/new`

Similar 4-step flow to New ADR:

1. Basics (name, description, version, risk level)
2. Pipeline — two sub-modes toggled by a segmented control:
   - **DSL editor:** raw Elixir Reactor definition in a code editor (Monaco or CodeMirror)
   - **Visual canvas:** the LiveSvelte + xyflow canvas scoped to this Skill's Reactor pipeline (see Section 9). Both modes are synchronized — editing one updates the other in real time.
3. Execution (type selector: Elixir function / shell script / HTTP API; execution body editor; timeout config)
4. Review & certify

### 6.10 Governance canvas

Route: `/graph`

Full-screen canvas showing the organization-wide graph of all ADR and Skill nodes and all governance edges between them. The left palette allows dragging new nodes onto the canvas. Clicking any edge opens its configuration panel (read-only unless the user has curator role). See Section 9 for full canvas specification.

### 6.7 Agent roster

Route: `/agents`

Table view of all registered agents. Columns: status dot, agent ID, role, queries (24h), compliance rate (bar + %), last active.

Clicking an agent opens a slide-over panel (not a new page) showing: full audit history for that agent, skills they have access to, and their RBAC role definition.

### 6.8 Audit log

Route: `/audit`

Full-page table. Filterable by: agent, action type (Query / Execute / Propose), outcome (Followed / Success / Flagged / Denied), date range.

### 6.9 Settings

Route: `/settings`

Sub-sections accessible via left-anchored sub-nav within the page:

- Agent roles (RBAC definitions)
- Policy rules (global constraints)
- Embedding model (OpenAI vs Ollama)
- MCP server config

---

## 7. Interaction Patterns

### 7.1 Conflict detection

Conflicts are detected in two places:

1. **Real-time in forms** — as the user types a title and decision statement, a debounced (500ms) semantic search fires against the existing ADR corpus. Results populate the conflict checker box. This is a read-only advisory; the form can be submitted with acknowledged conflicts.

2. **At submission time** — the backend re-runs conflict detection. If a new conflict is found that wasn't surfaced in the form, submission is blocked and the new conflict is shown. The user must acknowledge it before resubmitting.

3. **Agent proposals** — when an agent proposes a new ADR via MCP, the backend runs conflict detection synchronously. If the proposed ADR conflicts with a `locked` ADR, the proposal is auto-rejected and an audit log entry is created with outcome `denied`. The conflict alert bar on the overview page appears.

### 7.2 Status lifecycle

ADRs follow a strict state machine:

```
Proposed → Accepted → Deprecated
         ↘          ↘ Superseded
           Deprecated
```

- Only users with `senior-architect` role or higher can move an ADR from Proposed to Accepted.
- Accepted ADRs can be Deprecated or Superseded but not deleted.
- Superseding requires specifying the replacement ADR.
- Locked ADRs cannot transition state without explicit human approval (a two-step confirmation modal).

Skills follow a simpler lifecycle:

```
Pending → In review → Certified
                    ↘ Rejected (returns to Pending with comments)
```

### 7.3 Dismissing conflict alerts

The conflict alert bar on the overview page has a "Dismiss" button. Dismissal is session-only — refreshing the page restores the alert if the underlying conflict is unresolved. There is no persistent "snooze" for governance alerts.

### 7.4 Agent blocked state

When an agent is in `blocked` status, it appears in the roster with a red dot and its compliance bar renders in amber (regardless of percentage). Blocked agents cannot execute Skills flagged as `destructive`. The block reason is visible in the agent slide-over panel.

### 7.5 Canvas edge enforcement — activation rules

Edges on the Governance Canvas are not immediately enforced when drawn. Enforcement is gated on the source ADR's status:

| ADR status   | `enforcement_active` | Canvas edge appearance                       | Runtime behavior                              |
| ------------ | -------------------- | -------------------------------------------- | --------------------------------------------- |
| `proposed`   | `false`              | Dashed border on edge, amber "Pending" label | Edge stored, not traversed at invocation      |
| `accepted`   | `true`               | Solid edge per type encoding (see 9.3)       | Fully enforced on every invocation            |
| `deprecated` | `false`              | Grayed out, 40% opacity                      | Edge retained for audit history, not enforced |
| `superseded` | `false`              | Grayed out, strikethrough label              | Edge retained, not enforced                   |

When a Lead Developer transitions an ADR from `proposed` to `accepted`, all outbound edges from that node automatically flip to `enforcement_active: true`. This is a single Ash action (`genieos.Decisions.accept/2`) that updates the ADR status, flips all edge records in a single transaction, and calls `genieos.Graph.update_node/2` on the Rust NIF to update the in-memory graph. The canvas receives the update via LiveView push and re-renders affected edges without a page reload.

The reverse — deprecating an accepted ADR that has active enforcement edges — requires a confirmation modal listing all Skills whose runtime behavior will change. The Lead Developer must acknowledge each edge explicitly before the status transition is allowed.

### 7.6 Approval suspension flow

When an agent invokes a Skill with an active `approval` edge, execution is synchronously suspended:

1. The MCP handler returns `{ status: "pending_approval", request_id: "...", approver_roles: [...], governed_by: "ADR-004" }` to the agent immediately.
2. An `ApprovalRequest` record is created in the database.
3. The LiveView overview page displays a new alert bar (distinct from conflict alerts): blue background, `--blue-50`, "Approval required" label, with the agent ID, skill name, and governing ADR. This bar persists until the request is resolved.
4. Any logged-in user with a matching `approver_role` sees an "Approve" / "Reject" button inline in the alert bar. Clicking either resolves the request and sends a LiveView push to the MCP handler, which resumes or cancels the Reactor.
5. The agent polls (via MCP `get_approval_status` tool) until the request is resolved. Max wait: configurable, default 10 minutes. After timeout: auto-reject.

The approval alert bar stacks below the conflict alert bar if both are present. Maximum two alert bars visible at once. If more than two approvals are pending, they are collapsed into a single "N approvals pending — View all" bar.

### 7.7 Impact analysis — pre-change blast radius

Before any ADR status transition or content edit, a "View impact" action is available on the ADR detail page. It opens the Governance Canvas in read-only mode (`/graph?focus=ADR-004`) scoped to show:

- The target ADR node (centered)
- All outbound edges from that node
- All Skill nodes those edges connect to
- All agent roster entries currently authorized to call those Skills (shown as ghost annotations below each Skill node, not as full nodes)

This view is read-only. No edges can be authored from it. Its sole purpose is to make blast radius visible before a status change is committed. The canvas toolbar in this mode shows "Back to ADR" instead of the normal save/export controls.

### 7.8 Graph telemetry overlay

When the canvas is in default view mode, each Skill node displays a success-rate progress bar in its sub-row (from live execution data). This is always visible — it is not a toggle.

An additional **heatmap overlay** is available via a toolbar toggle labeled "Show execution heat." When active, each Skill node's background color shifts from `--bg-primary` to a color ramp based on 30-day execution volume: low volume (< 100 executions) stays white, medium (100–1,000) tints to `--amber-50`, high (> 1,000) tints to `--green-50`. This makes the most-used skills immediately visible in a large graph. The heatmap is cosmetic only and has no enforcement implications.

---

## 8. Data Models (UI perspective)

These are the shapes the frontend consumes from the API. Field names match the Ash resource attributes.

### ADR

```typescript
interface ADR {
  id: string; // "ADR-001"
  title: string;
  status: "proposed" | "accepted" | "deprecated" | "superseded";
  locked: boolean;
  module: string; // e.g. "core", "api", "jobs"
  tags: string[];
  decision_statement: string;
  rationale: string;
  alternatives_considered?: string;
  positive_consequences?: string;
  negative_consequences?: string;
  links?: string[];
  superseded_by?: string; // ADR id
  author: string;
  inserted_at: string; // ISO 8601
  updated_at: string;
  age_days: number; // pre-computed by API
  similarity_score?: number; // 0–1, present on search results
}
```

### Skill

```typescript
interface Skill {
  id: string; // "SKL-001"
  name: string; // snake_case, used as MCP tool name
  description: string;
  version: string; // semver, e.g. "v2.1"
  status: "pending" | "review" | "certified" | "rejected";
  risk: "safe" | "destructive";
  execution_type: "elixir" | "shell" | "http";
  input_schema: object; // JSON Schema
  execution_body: string;
  timeout_ms: number;
  executions: number;
  success_rate: number; // 0–100
  inserted_at: string;
  updated_at: string;
}
```

### Agent

```typescript
interface Agent {
  id: string; // "agent-7f3a" — truncated hash
  role: string; // "senior-architect" | "junior-patcher" | "code-reviewer"
  status: "active" | "idle" | "blocked";
  queries_24h: number;
  compliance_rate: number; // 0–100
  last_seen_at: string; // ISO 8601, displayed as relative ("2s ago")
  block_reason?: string;
}
```

### Audit entry

```typescript
interface AuditEntry {
  timestamp: string; // "14:32:01" display format, full ISO stored
  agent_id: string;
  action: "query" | "execute" | "propose";
  target_id: string; // ADR ID or Skill ID
  outcome: "followed" | "success" | "flagged" | "denied" | "ignored";
  latency_ms?: number; // null for non-executed actions
  governed_by?: string[]; // ADR IDs of edges that were evaluated during this invocation
}
```

### GraphEdge

```typescript
interface GraphEdge {
  id: string; // UUID
  source_id: string; // ADR id, e.g. "ADR-004"
  target_id: string; // Skill id, e.g. "SKL-003"
  edge_type: "precondition" | "constraint" | "audit" | "approval";
  enforcement_active: boolean; // true only when source ADR status === "accepted"
  metadata: PreconditionMeta | ConstraintMeta | AuditMeta | ApprovalMeta;
  created_by: string; // user id
  inserted_at: string;
  // canvas_layout is stored separately in canvas_layouts, never here
}

interface PreconditionMeta {
  argument_name: string;
  argument_type: string;
  validation_expr?: string; // Elixir expression string, evaluated in NIF
}

interface ConstraintMeta {
  assertion_module: string; // e.g. "genieos.Assertions.Idempotency"
  assertion_fn: string; // e.g. "assert_idempotent"
}

interface AuditMeta {
  fields: string[]; // argument names to capture in audit log
  retention_days?: number;
}

interface ApprovalMeta {
  trigger_context: "production" | "staging" | "any";
  approver_roles: string[];
}
```

### ApprovalRequest

```typescript
interface ApprovalRequest {
  id: string; // UUID
  skill_id: string;
  agent_id: string;
  governed_by: string; // ADR id of the approval edge
  approver_roles: string[];
  status: "pending" | "approved" | "rejected" | "timed_out";
  invocation_context: object; // snapshot of the agent's invocation args
  requested_at: string; // ISO 8601
  resolved_at?: string;
  resolved_by?: string; // user id
}
```

---

## 9. Governance Canvas (LiveSvelte + xyflow)

### 9.1 Purpose and architectural contract

The Governance Canvas is the primary authoring interface for the Rust graph engine. It is not a visualization layer over the database. Every edge drawn on the canvas **creates a runtime constraint** that is enforced synchronously on every MCP skill invocation. The canvas is infrastructure, not documentation.

The technology stack is **LiveSvelte + xyflow**. LiveView owns authoritative state (the saved graph, execution telemetry, certification status, ADR/Skill records). Svelte owns ephemeral canvas state (drag position, selection, hover, zoom/pan, unsaved edge configuration). The boundary is clean and must remain so — never let Svelte write directly to the database, and never let LiveView manage drag state.

The canvas is accessible at two routes:

- `/graph` — the full organization-wide governance graph: all ADR nodes, all Skill nodes, all edges.
- `/skills/:id/canvas` — scoped canvas for a single Skill's Reactor pipeline with its governing Decision nodes.

### 9.2 Node types

There are exactly two node types on the canvas. Do not introduce additional node types without updating this document.

#### Decision node (ADR)

Represents a single ADR from the Decision Registry.

```
Shape:        Rounded rectangle, 200px wide × 72px tall
Border:       2px, color encodes ADR status (amber = proposed, green = accepted)
Background:   --bg-primary
Header:       ADR ID in --font-mono 11px --text-tertiary
Title:        ADR title in 13px weight 500 --text-primary, max 2 lines truncated
Lock badge:   If locked: small lock icon + "Locked" pill in amber, top-right corner
Port:         Single output port, right edge, center-aligned
              (Decision nodes are always sources, never targets)
```

Decision nodes are **read-only** on the canvas. Their content cannot be edited from the canvas. Double-clicking a Decision node navigates to `/decisions/:id` in a new tab. Nodes are dragged onto the canvas from the Decision palette on the left sidebar — they cannot be created from scratch on the canvas.

Only ADRs with status `accepted` may have their edges enforced at runtime. Edges from `proposed` ADRs are stored in the graph but flagged as `pending_enforcement` — they appear on the canvas with a dashed border and do not block skill execution. This is visually distinct and must not be confused with active enforcement.

#### Skill node (Reactor step)

Represents a single certified Skill or a Reactor step within a Skill pipeline.

```
Shape:        Rectangle, 240px wide × 88px tall
Border:       0.5px --border-subtle (resting), 1.5px --text-primary (selected)
Background:   --bg-primary
Header row:   Skill name in --font-mono 12px --text-primary + risk badge + cert badge
Sub-row:      version in --font-mono 11px --text-tertiary + success rate bar (80px)
Input ports:  Left edge. One port per declared argument (typed, labeled).
              Plus one special "governance" port at the very top-left, visually
              distinct (square shape instead of circle, --amber-600 color).
Output port:  Right edge, center-aligned. Single port representing the step result.
```

The **governance port** is the only port that accepts connections from Decision nodes. Argument ports only accept connections from other Skill nodes' output ports (within the Reactor pipeline sub-canvas). Connecting a Decision node to an argument port is a type error — show a red snap-rejection animation and do not create the edge.

### 9.3 Edge types

There are four edge types. Each carries different runtime semantics and must be visually distinct. The visual encoding is not decorative — it tells the Lead Developer what enforcement will happen at runtime.

| Edge type      | Visual encoding                                     | Runtime behavior                                                               |
| -------------- | --------------------------------------------------- | ------------------------------------------------------------------------------ |
| `precondition` | Solid amber line, 2px, lock icon at midpoint        | Blocks execution if required argument is absent or fails validation            |
| `constraint`   | Dashed gray line, 1.5px, assertion icon at midpoint | Registers a post-execution assertion; triggers compensation if violated        |
| `audit`        | Dotted blue line, 1px, document icon at midpoint    | Enriches audit log entry with ADR ID and governed fields; never blocks         |
| `approval`     | Double solid red line, 2px, person icon at midpoint | Suspends execution pending human approval; only fires on trigger context match |

All edges flow from a Decision node's output port to a Skill node's governance port. Edges between Skill nodes (within the Reactor pipeline) are a separate concept — they represent data flow (argument passing) and are always plain gray lines with no enforcement semantics.

Edge midpoint icons are inline SVG, 12×12px. Never use emoji for edge icons.

#### Compensation overlay

A toggle in the canvas toolbar labeled "Show compensation paths." When active, it renders an additional set of dashed red reverse-edges showing the Reactor compensation traversal order (the path taken when a step fails). These edges are **read-only** — they are derived from the Reactor definition, not authored by the user. They are hidden by default because they double the visual density of the canvas.

### 9.4 Creating an edge (the core interaction)

1. User drags a Decision node from the left palette onto the canvas.
2. User hovers over the Decision node's output port — port highlights with a green ring.
3. User clicks and drags from the output port toward the target Skill node's governance port.
4. On hover over the governance port, the port highlights and a tooltip shows "Drop to add governance rule."
5. User releases. A **modal** appears immediately (not a side panel — the connection is not yet saved).
6. The modal asks: "What kind of governance relationship is this?" Four options rendered as radio cards with icon, label, and one-sentence description. The user selects one.
7. Based on the edge type selected, a second form section appears in the same modal:
   - **Precondition:** argument name (select from Skill's declared arguments), validation expression (optional, free text).
   - **Constraint:** assertion module (text input, Elixir module path), assertion function (text input).
   - **Audit:** fields to capture (multi-select from Skill's argument list), retention days (number, optional).
   - **Approval:** trigger context (select: `production` | `staging` | `any`), approver roles (multi-select from defined RBAC roles).
8. User clicks "Create edge." The modal closes. The edge appears on the canvas with its visual encoding.
9. LiveView receives a `phx-push` event with the edge data and calls `genieos.Graph.add_edge/2` — a Rust NIF call that updates the in-memory graph immediately. The edge is persisted to the database in the same transaction.

**Cancelling the modal** destroys the in-progress edge. No partial edges are stored. If the user closes the modal without completing configuration, the edge disappears.

### 9.5 Edge data model

```typescript
interface GraphEdge {
  id: string; // UUID
  source_id: string; // ADR id, e.g. "ADR-004"
  target_id: string; // Skill id, e.g. "SKL-003"
  edge_type: "precondition" | "constraint" | "audit" | "approval";
  enforcement_active: boolean; // false if source ADR is not "accepted"
  metadata: PreconditionMeta | ConstraintMeta | AuditMeta | ApprovalMeta;
  canvas_layout: {
    // stored as sidecar, not enforced by backend
    source_handle: string;
    target_handle: string;
  };
  created_by: string; // user ID
  inserted_at: string;
  updated_at: string;
}

interface PreconditionMeta {
  argument_name: string;
  argument_type: string;
  validation_expr?: string;
}

interface ConstraintMeta {
  assertion_module: string;
  assertion_fn: string;
}

interface AuditMeta {
  fields: string[];
  retention_days?: number;
}

interface ApprovalMeta {
  trigger_context: "production" | "staging" | "any";
  approver_roles: string[];
}
```

### 9.6 Runtime enforcement contract

This is the contract the Rust graph engine implements. The frontend must never assume enforcement happens lazily or asynchronously — it is synchronous on every invocation.

When an agent calls a Skill via MCP:

```
1. Graph traversal: collect all inbound edges for the target Skill node
   (O(k) where k = number of governance edges, typically < 10)

2. For each PRECONDITION edge where enforcement_active == true:
   a. Check invocation arguments for the required argument_name
   b. If missing or null: BLOCK. Return structured error:
      {
        blocked_by: "ADR-004",
        adr_title: "PII Encryption",
        adr_rationale: "...",
        missing_argument: "encryption_key",
        validation_rule: "..."
      }
   c. If validation_expr present: evaluate. If fails: BLOCK with same structure.

3. For each APPROVAL edge where enforcement_active == true:
   a. Check invocation context against trigger_context
   b. If triggered: SUSPEND execution. Create ApprovalRequest record.
      Return: { status: "pending_approval", request_id: "...", approver_roles: [...] }
   c. Execution resumes only when ApprovalRequest is resolved by a user
      with a matching role via the LiveView approval UI.

4. Register CONSTRAINT assertions in Reactor context (post-execution hooks).

5. Enrich AUDIT metadata in the current audit log record.

6. Execute the Reactor.

7. Post-execution: evaluate all registered CONSTRAINT assertions.
   If any fail: trigger Reactor compensation chain.
   Log constraint violation with ADR ID in audit record.
```

The structured error returned on PRECONDITION block is consumed by the calling agent. It contains enough information for the agent to self-correct (add the missing argument and retry) without requiring human intervention. This is the primary mechanism by which genieos reduces agent hallucinations — the agent receives architectural intent, not just a denial.

### 9.7 Canvas layout and toolbar

```
┌─────────────────────────────────────────────────────────────────────┐
│  Topbar: "Governance Graph" breadcrumb  │  Save  │  Export DSL  │  ⋮ │
├──────────┬──────────────────────────────────────────────────────────┤
│  Palette │                                                          │
│          │                   xyflow canvas                         │
│ Decisions│                   (infinite, pannable, zoomable)        │
│ ──────── │                                                          │
│ [ADR-001]│                                                          │
│ [ADR-002]│                                                          │
│ [ADR-003]│                                                          │
│  ...     │                                                          │
│          │                                                          │
│ Skills   ├──────────────────────────────────────────────────────────┤
│ ──────── │  Toolbar (bottom of canvas, not top):                   │
│ [SKL-001]│  [Fit view] [Zoom +/-] [Show compensation] [Minimap]    │
│ [SKL-002]│                                                          │
│  ...     │                                                          │
└──────────┴──────────────────────────────────────────────────────────┘
```

**Palette** (left, 200px wide, scrollable):

- Two sections: Decisions and Skills.
- Each item is a small drag handle card: ID (mono) + truncated title + status badge.
- Filter input at top of each section.
- Items already present on the canvas are grayed out but still draggable (allows placing the same ADR on multiple canvas views).

**Toolbar** (bottom of canvas viewport, not top — keeps the canvas uncluttered):

- Fit view, zoom controls, show compensation toggle (off by default), minimap toggle.
- "Save" publishes the current canvas state to LiveView and triggers the NIF graph update.
- "Export DSL" generates the Elixir Reactor module code for the current pipeline and opens it in a code panel on the right.

**Minimap**: optional, shown in bottom-right corner of the canvas. Renders a scaled-down overview of the full graph. Toggle via toolbar.

### 9.8 Canvas persistence and layout metadata

The xyflow node positions and edge routing are not part of the Ash resource schema. They are stored as a companion JSON blob in a `canvas_layouts` table, keyed by `graph_id` (for the organization graph) or `skill_id` (for a skill pipeline canvas). The enforcement-relevant data (edge type, metadata) lives in the `graph_edges` Ash resource. The visual layout is purely cosmetic and is never used for enforcement decisions.

When loading the canvas, the frontend merges the `graph_edges` records (from the Ash API) with the `canvas_layouts` blob (from a separate endpoint) to reconstruct the full xyflow state. If a `graph_edge` record exists but has no corresponding layout entry, the node is auto-positioned using Dagre DAG layout.

### 9.9 Impact analysis view

Accessible from any ADR detail page (`/decisions/:id`) via a "View graph impact" button. Opens the Governance Canvas scoped to show only the target ADR node and all Skill nodes it governs, with their edges. All other nodes are hidden. This is a read-only view — no edge authoring.

From this view, the Lead Developer can see the blast radius before changing an ADR's status or rationale. A status change on a locked ADR that has 8 outbound precondition edges affecting 3 destructive Skills is immediately visible before confirmation.

### 9.10 LiveView ↔ Svelte boundary

The following state is owned by **LiveView** (authoritative, persisted):

- All `graph_edges` records (id, type, metadata, enforcement_active)
- All ADR and Skill node records
- Canvas layout blob (node positions)
- Execution telemetry per node (success rate heatmap overlay data)
- Approval requests and their status

The following state is owned by **Svelte** (ephemeral, never persisted directly):

- Current drag position of any node
- Which nodes/edges are selected
- Hover state
- Zoom level and pan offset
- In-progress edge (drawn but not yet configured via modal)
- Unsaved node position changes (flushed to LiveView on "Save")

LiveView pushes updates to the Svelte canvas via `phx-push` / `pushEvent`. Svelte sends canvas actions to LiveView via `pushEvent("canvas_action", payload)`. The Svelte component never calls `fetch` or makes HTTP requests directly.

---

## 10. Accessibility

- All form fields have associated `<label>` elements with `for` attributes matching input `id`s.
- Required fields are marked with a visible asterisk (`*`) in the label AND `required` attribute on the input.
- Color is never the sole indicator of state. Every badge has a text label. Every status dot has an adjacent text label.
- Focus rings use `box-shadow: 0 0 0 3px rgba(15,14,12,0.06)` — visible without disrupting layout.
- Conflict alert bars use `role="alert"` so screen readers announce them immediately.
- The step bar uses `aria-current="step"` on the active step.
- Icon-only buttons (e.g. tag remove "×") must have `aria-label`.

---

## 11. What not to do

- **Do not use gradients, shadows, or blur.** Flat surfaces only.
- **Do not use color decoratively.** Every color use must encode a specific state from section 3.1.
- **Do not collapse or hide conflict alerts** behind toggles or accordions by default.
- **Do not use font-weight 600 or 700.** Maximum is 500.
- **Do not use emoji as icons.** SVG stroke icons only.
- **Do not add a second scroll context** inside a panel (no `overflow: auto` on panel children). If a list is long, paginate.
- **Do not use `position: fixed`** for any UI element (incompatible with iframe-embedded contexts). Use sticky positioning or in-flow layout for the footer bar and step bar.
- **Do not put prose or explanatory text inside the mockup HTML.** UI copy belongs in components; design rationale belongs in this document.
- **Do not use tables for layout.** Tables are for the audit log only.
- **Do not bypass the conflict checker.** Any ADR or Skill submission flow must run conflict detection. Skipping it for "simple" cases is not acceptable.
- **Do not treat the canvas as documentation.** Every edge on the Governance Canvas is a runtime enforcement contract. If an edge is drawn, it is enforced (or pending enforcement if the ADR is not yet accepted). There are no "informational" edges.
- **Do not allow Decision nodes to be edited from the canvas.** They are read-only projections of ADR records. All edits happen at `/decisions/:id`.
- **Do not connect Decision nodes to Skill argument ports.** Decision nodes connect only to the Skill governance port (the square port). Connecting to an argument port is a type error and must be rejected with a snap-back animation.
- **Do not store canvas layout data in the `graph_edges` Ash resource.** Node positions and edge routing are cosmetic and live in the `canvas_layouts` companion blob. The enforcement-relevant schema must never include layout fields.
- **Do not allow partial edges.** If the edge configuration modal is dismissed without completion, the in-progress edge is destroyed. No edge is stored without a fully configured `EdgeMetadata` payload.
- **Do not render compensation overlay edges by default.** The compensation toggle is off by default. Turning it on is an explicit mode the user activates. Compensation paths shown without this toggle would make the default canvas unreadable.
- **Do not let Svelte call the database or HTTP API directly.** All persistence goes through LiveView via `pushEvent`. Svelte owns only ephemeral drag/selection/zoom state.
- **Do not enforce edges from `proposed` ADRs.** Only `accepted` ADR edges are enforcement-active. Proposed ADR edges appear on the canvas with dashed borders and `enforcement_active: false`. They are stored but do not participate in the runtime traversal.
