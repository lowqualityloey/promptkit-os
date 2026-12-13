# Design System Reference — Mockup Ingestion, Presets & Deep Examples

This reference provides conditional supplementary explanations, optional Figma and visual-mockup ingestion mechanics, extended architecture diagrams, section-rhythm layout patterns, utility/operator theme presets, deep reference tables, and extended component examples for `workflows/design-system.md` and its UI Delivery Gate Checklist. It is not an independent policy authority.

`workflows/design-system.md` remains authoritative for the `D0–D3` design ceremony tiers, the Surface Mode gate and External Design Skill Delegation, the No-DESIGN.md Visual Floor, all 8 workflow steps, the Completion Criteria, the Design Study Protocol, both `(A) Universal Non-Negotiables` and `(B) Default Anti-Slop Aesthetics` parts of the UI Delivery Gate Checklist, and every normative UI quality and applicability rule. Each canonical protocol remains authoritative for its own domain-specific requirements, such as [`protocols/rendered-ui-evidence.md`](../../protocols/rendered-ui-evidence.md). This reference may explain, illustrate, or tabulate those requirements but must not introduce, override, or replace them.

Load this file only when optional mockup ingestion mechanics, an extended architecture diagram, a section-rhythm layout pattern, a utility/operator theme preset, a deep reference table, or an extended component example is needed. Ordinary UI work must never require it. Where supplementary wording differs from its authoritative source, follow the source that owns that requirement.

## Mockup Ingestion Mechanics

These mechanics apply when translating visual assets from design tools (Figma, Sketch, Penpot, or screenshot mockups) into a project. The mockup is an aesthetic specification, not executable code.

### 1. Supported Input Modalities
- **Visual Mockup / Screenshot**: Pasting UI screenshots directly into the prompt.
- **Figma Dev Mode / Layout Inspection**: Auto-layout properties (direction, padding, item gaps, alignment constraints).
- **Design Tokens / Variables**: Exported Figma Variables, Tokens Studio JSON, or CSS custom properties.
- **Direct MCP Integration**: Querying nodes and style properties via a Figma MCP server.

### 2. The 4-Stage Ingestion Sequence
```text
┌─────────────────────────────────────────────────────────────┐
│                 FIGMA-TO-CODE INGESTION PIPELINE            │
├─────────────────────────────────────────────────────────────┤
│ 1. Token Extraction     ──> Update DESIGN.md & CSS variables│
│    (Zero hardcoded hex codes; map to semantic token aliases)│
├─────────────────────────────────────────────────────────────┤
│ 2. Layout Translation   ──> Auto-Layout to semantic Flex/Grid│
│    (Direction, gaps, alignments -> responsive Tailwind/CSS) │
├─────────────────────────────────────────────────────────────┤
│ 3. Architecture Mapping ──> 5-Layer UI Component Tree       │
│    (Headless Radix/Aria + CVA variants + Slot composability)│
├─────────────────────────────────────────────────────────────┤
│ 4. Blindspot Remediation──> Reflow, Skeletons & Tap Targets │
│    (Audit mobile stacking, ≥44px targets, loading/empty)    │
└─────────────────────────────────────────────────────────────┘
```

### 3. Mockup Blindspot Remediation Checklist

Figma frames are static desktop or mobile snapshots that frequently omit critical engineering realities. Remediate these blindspots before writing component code:

1. **Responsive Reflow over Fixed Widths**:
   - Replace static pixel widths (e.g., `w-[384px]`, `w-[1200px]`) with fluid containers (`w-full max-w-md mx-auto`) and collapsible flex/grid layouts.
   - Collapse horizontal navigation or multi-column grids into single-column flows on small viewports.
2. **Touch Targets (~44×44px target; 24×24px AA floor)**:
   - Designers frequently draw compact 16px–24px icons or links. Give primary interactive controls a practical hit area of ~44 × 44px using padding or invisible touch expanders (`min-h-[44px] min-w-[44px]`); WCAG 2.2 AA's floor (SC 2.5.8) is 24 × 24px with spacing/equivalent/inline exceptions — inline text links are not required to become 44px boxes.
3. **Async Content Resilience**:
   - Mockups only show the happy data state. Author content-shaped loading skeletons, empty states with clear calls to action, and error recovery banners for surfaces where async loading or empty states actually apply.
4. **Accessible Interaction States**:
   - Add keyboard `:focus-visible:ring-2` focus rings, Escape key dismissal, and explicit `aria-label` attributes on icon-only buttons.
5. **Text Truncation & Overflow Safeguards**:
   - Add `min-w-0` to flex/grid containers and use `truncate` or `line-clamp-*` to prevent long dynamic content from blowing out the layout.

## Extended Architecture Diagram

The 5-layer model `workflows/design-system.md` compresses to a list:

```text
┌─────────────────────────────────────────────────────────────┐
│               MODERN UI COMPONENT ARCHITECTURE              │
├─────────────────────────────────────────────────────────────┤
│ 1. Design Tokens & Aesthetic Foundation Layer               │
│    (Brand palette, semantic aliases, type clamp, radii)     │
├─────────────────────────────────────────────────────────────┤
│ 2. Accessible Interaction Layer (stack-agnostic)            │
│    (Semantic HTML + headless primitives — e.g. Radix UI /   │
│     React Aria — for focus-visible, ARIA, focus traps)      │
├─────────────────────────────────────────────────────────────┤
│ 3. Style & Variant Layer (project styling system)           │
│    (e.g. Tailwind CSS v4 + CVA; compositor-only motion)     │
├─────────────────────────────────────────────────────────────┤
│ 4. Composable Component Layer (project framework idioms)    │
│    (e.g. Radix Slot asChild, ternaries, derived state)      │
├─────────────────────────────────────────────────────────────┤
│ 5. Mobile Ergonomics & Responsive Reflow Layer              │
│    (~44px tap targets, min-w-0 flex, dvh, safe-area insets) │
└─────────────────────────────────────────────────────────────┘
```

## Utility / Operator Theme Preset Values

The exact `oklch()` starting values behind Preset A and Preset B in Step 1. They are utility/operator defaults, lifted on `Persuade` / `Experience` surfaces by an expressive brief, brand kit, or active external design skill.

| Preset | Theme | Canvas | Card | Ink | Hairline | Signal |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Cobalt Dev-Tool | Light | `oklch(98.5% 0.004 250)` | — | `oklch(22% 0.016 258)` | `oklch(88% 0.008 250)` | Cobalt `oklch(56% 0.22 256)` |
| Cobalt Dev-Tool | Dark | `oklch(14% 0.010 255)` | `oklch(18% 0.012 255)` | `oklch(93% 0.006 255)` | — | Cobalt `oklch(65% 0.21 256)` |
| Hum Warm Editorial | Light | `oklch(97% 0.012 80)` | — | `oklch(20% 0.015 65)` | `oklch(86% 0.010 80)` | Terracotta `oklch(58% 0.18 45)` |
| Hum Warm Editorial | Dark | `oklch(15% 0.012 60)` | `oklch(19% 0.014 60)` | `oklch(92% 0.008 75)` | — | Terracotta `oklch(68% 0.17 50)` |

## Section Rhythm Patterns

The three layout rhythms Step 1 refers to by genre:

- *Asymmetric Split*: Left-aligned punchy headline + right-aligned interactive artifact (working terminal or API demo).
- *Editorial Magazine*: Asymmetric columns, rich pull-quotes, and generous whitespace.
- *Dense Workbench*: Sticky side-rail navigation, tabular data strips, and monospace telemetry.

## Type-Safe Variant Component Sample (React + CVA)

The full implementation example Step 4 summarizes. It is one idiomatic form for a React + Tailwind project; port the variant, focus-visible, disabled, and press contract to the project's own styling system.

```typescript
import * as React from 'react';
import { cva, type VariantProps } from 'class-variance-authority';
import { Slot } from '@radix-ui/react-slot';

export const buttonVariants = cva(
  'inline-flex items-center justify-center rounded-md text-sm font-medium transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-2 disabled:pointer-events-none disabled:opacity-50 min-h-[44px] px-4 py-2 select-none active:scale-[0.98]',
  {
    variants: {
      variant: {
        primary: 'bg-primary text-primary-foreground hover:bg-primary/90',
        secondary: 'bg-secondary text-secondary-foreground hover:bg-secondary/80',
        outline: 'border border-input bg-background hover:bg-accent hover:text-accent-foreground',
        ghost: 'hover:bg-accent hover:text-accent-foreground',
        destructive: 'bg-destructive text-destructive-foreground hover:bg-destructive/90',
      },
      size: {
        sm: 'min-h-[44px] h-11 px-3 text-xs',
        md: 'min-h-[44px] h-11 px-4 text-sm',
        lg: 'min-h-[48px] h-12 px-6 text-base',
        icon: 'min-h-[44px] min-w-[44px] h-11 w-11 p-0',
      },
    },
    defaultVariants: {
      variant: 'primary',
      size: 'md',
    },
  }
);

export interface ButtonProps
  extends React.ButtonHTMLAttributes<HTMLButtonElement>,
    VariantProps<typeof buttonVariants> {
  asChild?: boolean;
}

export const Button = React.forwardRef<HTMLButtonElement, ButtonProps>(
  ({ className, variant, size, asChild = false, ...props }, ref) => {
    const Comp = asChild ? Slot : 'button';
    return (
      <Comp
        className={buttonVariants({ variant, size, className })}
        ref={ref}
        {...props}
      />
    );
  }
);
Button.displayName = 'Button';
```
