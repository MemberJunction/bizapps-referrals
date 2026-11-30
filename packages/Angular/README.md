# `@mj-biz-apps/referrals-ng`

Angular 21 client workspace components, custom entity forms, hero panels, and embeddable finder widget for **MemberJunction BizApps Referrals**.

## Workspace Components

| Component | Resource Key | Description |
| --- | --- | --- |
| `ReferralsSeekerIntakeComponent` | `ReferralsSeekerIntakeResource` | Guided seeker intake, conflict screening, and urgency-aware SLA match preview |
| `ReferralsProInboxComponent` | `ReferralsProInboxResource` | Member specialist lead inbox, availability window manager, and outcome capture |
| `ReferralsOpsTelemetryComponent` | `ReferralsOpsTelemetryResource` | Operational KPIs, SLA sweep trigger, supply-demand gap matrix, and cascade pipeline |
| `ReferralsReportGalleryComponent` | `ReferralsReportGalleryResource` | Domain-filtered SLA compliance, cascade funnel, partner ledger, and equilibrium analytics |
| `ReferralsCredentialDirectoryComponent` | `ReferralsCredentialDirectoryResource` | Verified specialist directory and credential verification queue |
| `ReferralsEscalationConsoleComponent` | `ReferralsEscalationConsoleResource` | Open escalations grouped by level with Acknowledge/Resolve/Dismiss/Reopen and AI Advisor |
| `ReferralsReciprocityScorecardComponent` | `ReferralsReciprocityScorecardResource` | Quarterly give/receive reciprocity ranking, acceptance rates, and attributed fees |

## MJ UI Primitives Adoption

The five dashboard and workbench components (`escalation-console`, `reciprocity-scorecard`, `ops-telemetry`, `report-gallery`, and `pro-inbox`) render surfaces, KPIs, cards, badges, metrics, and list rows using `@memberjunction/ui-primitives-core/angular` standalone primitives and semantic `--mj-*` design tokens:

- **`MJSurfaceComponent` (`mj-surface`)**: Bare frameless outer layout containers (`Level="bare" [Frameless]="true" Padding="none"`).
- **`MJStatTileComponent` (`mj-stat-tile`) & `MJMetricComponent` (`mj-metric`)**: KPI tiles across Escalation Console, Reciprocity Scorecard, Ops Telemetry (including the interactive Open Escalations tile), and Report Gallery, plus compact metric cells in Reciprocity Scorecard rows.
- **`MJCardComponent` (`mj-card`)**: Escalation cards, AI advisor containers, scorecard/telemetry table cards, analytics panels, and Pro Inbox split panes.
- **`MJRowComponent` (`mj-row`)**: Ranked scorecard rows, interactive Pro Inbox cascade lead items (`[Selected]` + `(AfterSelect)`), and conflict-party rows.
- **`MJBadgeComponent` (`mj-badge`)**: Status, trigger, coverage, category, readiness, and role pills mapped via semantic `Tone` and `Variant` inputs.

Each primitive is imported standalone in its host component without altering `ReferralsModule` declarations/exports, `lib/forms/**`, or `lib/form-panels/**`.

## Development

```bash
pnpm --filter @mj-biz-apps/referrals-ng build   # ngc + referrals-finder custom element bundle
pnpm --filter @mj-biz-apps/referrals-ng test    # Vitest DOM & readiness suite
```
