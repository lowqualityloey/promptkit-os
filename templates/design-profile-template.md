# Brand & Design Identity Specification (`DESIGN.md`)

> **Instructions for AI**: Read this file during every session. This document is the single source of truth for the project's visual identity, styling tokens, typography, surfaces, and anti-slop design guardrails. All UI code must conform to these rules.
>
> **Single-owner note**: When an external design skill (e.g. Impeccable or Hallmark, a studio/brand skill) owns visual direction, **it authors this file**; `pk:design` verifies accessibility, responsive reflow, applicability-based states, and rendered-UI evidence instead of writing a competing token file. Rules marked *utility default* below bind `Operate` / `Read` surfaces and may be overridden by an expressive brief or that skill.

---

## 1. Brand Essence & Visual Character

### Resolution Status
> Resolve every section below before treating any `DESIGN.md` value as authoritative. Placeholder examples in brackets are illustrations, never decisions.
- [ ] Brand identity resolved (product name, personality)
- [ ] Surface mode resolved (Operate / Read / Persuade / Experience)
- [ ] Theme resolved (preset accepted or custom; light/dark default)
- [ ] Typography resolved (pairing accepted or system stack waived)
- [ ] Icon strategy resolved (single family chosen, or text-only navigation declared)
- [ ] Accessibility target resolved (contrast + touch-target floor)
- [ ] Responsive strategy resolved (reflow + viewport rules)

---

## 1.1 Brand Identity Fields
- **Product Name**: [e.g., Shelf / Acme Analytics]
- **Surface Mode**: [`Operate` | `Read` | `Persuade` | `Experience`] — `Operate` / `Read` surfaces follow the utility defaults marked below; `Persuade` / `Experience` surfaces may override them per the accepted brief or active external design skill.
- **Theme Preset**: [Custom | Cobalt Dev-Tool (Cool Technical) | Hum Warm Editorial (Artisanal Humanist)]
- **Brand Personality**: [e.g., Clean, industrial, high-signal, utilitarian, editorial]
- **Theme Default**: [Light theme default | Dark theme default | System auto with toggle]
- **Aesthetic Tone**: [Grounded matte surfaces, 1px ruler-drawn hairlines, generous whitespace, high contrast, zero unnecessary decoration]

---

## 2. Color Palette & Anti-Slop Guardrails
> 🚫 **Anti-Slop Rule**: Never use generic AI blue-to-purple / cyan gradients, rainbow glow backdrops, or neon pastel palettes. All colors must derive strictly from the tokens below.
>
> 💡 **The 5% Signal Rule (*utility default*)**: On `Operate` / `Read` surfaces saturated accent color occupies less than 5% of any viewport area, used strictly for optical signals (active tabs, focus rings, primary action buttons, status badges), never as a decorative background wash. Expressive `Persuade` / `Experience` surfaces follow the accepted brand system instead; contrast stays non-negotiable.
>
> 💡 **Figma / Design Tool Ingestion**: When extracting colors from Figma Variables, Tokens Studio, or Dev Mode, normalize them into the semantic tokens below. Never permit an AI assistant to paste raw arbitrary hex codes directly into JSX or CSS classes.
>
> 💡 **Token discipline**: In application component and layout code, consume semantic tokens only — no raw hex colors or `font-family` declarations outside designated token-definition layers (`:root`, `.dark`, `[data-theme]`, `@theme`, or theme config) and labeled documentation examples.

### Core Dual-Mode Color Tokens (Chromatic Tinting)
- **Paper & Ink (No Pure `#000` or `#fff`)**:
  - Background (Light Canvas): `oklch(96–98.5% 0.005–0.015 <anchor hue>)` [e.g., `#f8fafc` or `#fbfaf7`]
  - Background (Dark Canvas): `oklch(13–16% 0.008–0.015 <anchor hue>)` [e.g., `#0f172a` or `#181412`]
  - Surface Card (Light): Matte ground with 1px border
  - Surface Card (Dark): `+3% to +5%` lighter than dark canvas (`oklch(17–19%)`), never darker
  - Foreground / Ink (Light): `oklch(18–22% 0.015 <anchor hue>)` (Deep charcoal, not `#000`)
  - Foreground / Ink (Dark): `oklch(92–95% 0.006 <anchor hue>)` (Soft parchment, not harsh `#fff`)
  - Border Hairline: 1px mechanical rule (`oklch(86–90%)` light / `oklch(22–26%)` dark)
  - **Canvas vs. elevated surface**: The prohibition on raw `#000000` / `#ffffff` applies to canvas backgrounds and primary ink. Elevated card/popover surfaces (`--surface-card`, `--surface-popover`) and foreground-on-accent text (`--primary-foreground`, `--destructive-foreground`) may use `#ffffff` where contrast requires it; the canvas itself stays tinted paper.
- **Brand Primary**: [e.g., Cobalt `#0055ff`, Indigo `#4f46e5`, Terracotta `#c25934`, or a product-derived hex/OKLCH anchor]
- **Brand Secondary**: [e.g., Slate `#64748b`, Muted Graphite, or a lighter/darker tint of the resolved brand anchor]
> These bracketed values are illustrations, never defaults. Resolve the product's own anchor hue before writing tokens. If the product's brand identity cannot be established from the repository or brief, propose 2–3 distinct visual directions (anchor hue + rationale) and request a human decision rather than silently picking a color.
- **Deliberate Signal Accent**: [e.g., Electric Cobalt, Ochre Gold, or Terracotta]. **Used at key focal moments only (<5% of viewport).**
- **Semantic Feedback**:
  - Success: `#10b981` (Emerald)
  - Destructive / Error: `#e11d48` (Rose)
  - Warning: `#f59e0b` (Amber)
  - **Brand vs. semantic boundary**: Never promote `--color-success-*` (Emerald) into `--primary` or brand navigation unless the resolved brand identity intentionally chooses green. Semantic success stays a feedback signal.

---

## 3. Typography Hierarchy & Zero-Cost Rules

### Zero-Byte Native System Font Stacks (*utility default*)
External font downloads are not required on utility surfaces. Modern system fonts provide zero-latency, zero-layout-shift rendering; an expressive brief or active external design skill may substitute a display/web pairing, which then becomes the recorded choice.
- **Heading / Display Font**: `system-ui, -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif`
  - Optional Web Pairing: Space Grotesk, Cabinet Grotesk, or Instrument Serif.
- **Body Font**: `system-ui, -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif`
  - Optional Web Pairing: Inter, Geist.
- **Code & Numeric Font**: `ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, 'Liberation Mono', monospace`
  - Optional Web Pairing: JetBrains Mono, Fira Code.

### Mandatory Typographic Craft Rules
- **No Italic Titles**: Headings and display titles must stay roman/upright (`font-style: normal`). An italicized word inside a title (`Built to <em>think</em>`) is an unmistakable AI tell.
- **Tabular Numbers**: Mandatory `font-variant-numeric: tabular-nums` for timers, financial counters, and data tables to eliminate column jitter.
- **Balanced Headings**: Use `text-wrap: balance` or `text-pretty` to prevent orphan words (widows).
- **Body Readability**: Minimum 1.5 line height (`leading-relaxed`).
- **Punctuation Standard**: Always use real ellipsis (`…`), curly quotes (`“”`), and non-breaking spaces for units (`10&nbsp;MB`, `⌘&nbsp;K`).
- **Fluid Scaling**: Translate static desktop font sizes from Figma mockups into responsive `clamp()` rules (e.g., `text-[clamp(1.5rem,3vw,2.25rem)]`) rather than fixed pixel dimensions to ensure clean mobile reflow.

---

## 4. Surfaces, Radius & Elevation
- **Hairlines Over Blur (*utility default*)**:
  - Depth is created via 1px crisp mechanical borders (`--border-hairline`), not blurred drop shadows.
  - Cards and list rows sit flat and matte. An expressive surface may layer elevation, texture, or ambient gradients when its accepted direction calls for them.
- **No Hand-Drawn Fake Chrome**:
  - Never draw fake browser address bars (URL pills with red/yellow/green traffic-light dots) or fake phone frames. Real screenshots sit matte in a clean `<figure>` with a 1px hairline border.
- **Border Radii (Intentional Hierarchy)**:
  - Small elements (badges, tags): `rounded-sm` (4px)
  - Standard controls (buttons, inputs): `rounded-md` (6px)
  - Containers (cards, dialogs): `rounded-lg` (8px)
  - 🚫 **Anti-Pill Rule**: Reserve `rounded-full` strictly for avatar circles and indicator dots. Do not create uniform pill-shaped cards, buttons, or inputs.
- **Glassmorphism Dose Cap**:
  - Dose cap: At most 1–2 frosted (`backdrop-blur`) surfaces across an entire view.

---

## 5. Mobile Ergonomics & Responsive Reflow
- **Touch Target Guidance**: Primary controls (buttons, inputs, toggles) should target a hit area of ~**$44 \times 44\text{px}$** where practical, with $\ge 8\text{px}$ finger spacing. The WCAG 2.2 AA floor (SC 2.5.8) is $24 \times 24\text{px}$ with spacing/equivalent/inline exceptions — inline text links are exempt from the 44px target.
- **Reflow over Shrinking**: Multi-column grids must collapse and stack into single-column flows on mobile viewports.
- **Zero Horizontal Scroll**: Fix intrinsic overflow at its source first: all flex/grid children must declare `min-w-0` to allow clean text truncation (`truncate`, `line-clamp-*`), image/media-bearing grid tracks must use `minmax(0, 1fr)`, media must carry `max-w-full h-auto`, and wide tables/code must use isolated `overflow-x-auto` wrappers. Apply `overflow-x: clip` only where safe on outer viewport containers without clipping intentional scroll regions, overlays, or `:focus-visible` indicators.
- **Viewport Units**: Use `dvh` (dynamic viewport height) for full-screen dialogs and drawers; never use `100vh`.
- **Safe-Area Insets**: Fixed bottom bars and sticky navigation must include `env(safe-area-inset-bottom)`.

---

## 6. Motion & Interaction Rules
- **The Applicability-Based State Contract**:
  - Every interactive element must implement all states applicable to its role: `default` and `:focus-visible` universally; `hover` and `:active` for pointer-interactive elements; `disabled` for disableable controls; `loading`, `error`, `success` for async/stateful controls. Text-only navigation links owe only `default` and `:focus-visible`.
- **Compositor-First Motion**: Prefer animating `transform` and `opacity`; `color`, `background-color`, and `border-color` transitions are permitted for interaction feedback. Never animate layout-affecting properties. Never use `transition: all`.
- **Physical Press Feedback**: Buttons compress with `active:scale-[0.98]`.
- **Reduced Motion**: Always provide reduced-motion fallbacks (`@media (prefers-reduced-motion: reduce)`).
- **No Endless Loops**: No unprompted pulsing, floating, or bouncing animations.

---

## 7. Universal Icon System Standards ([Iconify](https://icon-sets.iconify.design/))
- **Authoritative Catalog**: Use [Iconify](https://icon-sets.iconify.design/) to verify exact icon names and SVG paths without requiring an npm package dependency.
- **Single-Family Consistency**: Pick one primary icon set per project (applied to icons that exist; text-only navigation and controls remain complete without icons):
  - *Lucide*: Clean, modern SaaS and web apps.
  - *Radix Icons*: High-density developer tools and compact dashboards.
  - *Phosphor*: Warm, editorial, and humanist products.
  - *Tabler*: Expressive, wide-domain application suites.
- **Brand Logos**: Always pull official third-party brand marks (GitHub, Stripe, PostgreSQL, Docker, Figma) from Iconify's `simple-icons` collection. Never draw manual brand paths.
- **Sizing & Inheritance**: Standardize sizes (`14px`, `16px`, `20px`), use `currentColor` for automatic state/theme inheritance, and give icon hit areas ~$44 \times 44\text{px}$ where practical (AA floor $24 \times 24\text{px}$, SC 2.5.8).

---

## 8. Content Integrity & Honest Copy
- **Zero Fabricated Metrics**: Never invent marketing statistics (*"+47% conversion"*, *"trusted by 50,000+ teams"*) or hallucinated social proof logo bars.
- **Built for the Job**: Lead screens with their actual primary utility. Never pad empty space with filler stat strips, testimonial grids, logo walls, or unrequested newsletter footers.
- If real metrics are unavailable, use authentic qualitative descriptions, placeholders (`"—"`, `[metric to confirm]`), or select a structural layout that does not depend on stat counters.
