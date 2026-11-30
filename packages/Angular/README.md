# `@mj-biz-apps/referrals-ng`

Angular 21 workspace components, entity forms, hero panels, and embeddable finder widget for **MemberJunction BizApps Referrals**.

## UI Primitives Adoption

The five core Referrals dashboard and workbench resources compose [`@memberjunction/ui-primitives-core/angular`](https://github.com/MemberJunction/MJ/tree/next/packages/UI/primitives-core) primitives while preserving existing page geometry and `--mj-*` semantic design tokens:

| Component | Class | Primitives Composed |
| --- | --- | --- |
| Escalation Console | `ReferralsEscalationConsoleComponent` | `mj-surface` (`Level="bare"`, `[Frameless]="true"`, `Padding="none"`), `mj-stat-tile`, `mj-card`, `mj-badge`, `mj-row`, `mj-icon` |
| Reciprocity Scorecard | `ReferralsReciprocityScorecardComponent` | `mj-surface`, `mj-stat-tile`, `mj-card`, `mj-badge`, `mj-row`, `mj-icon` |
| Ops Command Telemetry | `ReferralsOpsTelemetryComponent` | `mj-surface`, `mj-stat-tile` (including interactive `Open Escalations` tile), `mj-card`, `mj-badge`, `mj-row`, `mj-icon` |
| Report Gallery | `ReferralsReportGalleryComponent` | `mj-surface`, `mj-stat-tile`, `mj-card`, `mj-badge`, `mj-row`, `mj-icon` |
| Member Pro Lead Inbox | `ReferralsProInboxComponent` | `mj-surface`, `mj-card`, `mj-row` (interactive lead items & conflict screening rows), `mj-badge`, `mj-icon` |

### Styling, Accessibility & Dependency Standards

- **Design Tokens Only**: All component templates and styles use semantic `--mj-*` CSS custom properties exclusively (zero hardcoded `#hex`, `rgb()`, or `hsl()` literals).
- **Root Surface Geometry**: Each dashboard wraps its `<mj-page-body>` content in `<mj-surface Level="bare" [Frameless]="true" Padding="none">` so the host layout rhythm stays unchanged.
- **WCAG 4.1.2 Row Hygiene**: Interactive `<mj-row [Interactive]="true">` items (such as Pro Lead Inbox cascade items) contain no nested `<button>`, `<a href>`, `<input>`, `<select>`, or `<textarea>` controls.
- **FontAwesome 6 Solid Icons**: Page headers and chrome use `fa-solid` icon classes exclusively.
- **Host-Aligned Peers**: Declares `@memberjunction/ui-primitives-core` and `@memberjunction/ng-dashboard-viewer` at `^6.3.0-edge.1` and keeps `@angular/*` dependencies on caret pins (`^21.1.3`).

## Build & Test

`packages/Angular/vitest.config.ts` pins `@angular/*` and `@memberjunction/global` to single canonical resolutions and inlines `@memberjunction/ui-primitives-core` and `@memberjunction/ng-*` so Vitest runs cleanly inside multi-repo `mj-next-workspace` CI environments as well as standalone checkouts.

```bash
pnpm --filter @mj-biz-apps/referrals-ng run build
pnpm --filter @mj-biz-apps/referrals-ng run test
node packages/Angular/e2e/verify-primitives-playwright.mjs
```
