# @mj-biz-apps/referrals-ng

## 7.1.0

### Minor Changes

- 8602781: Expose 8 compiled Referrals dashboard and Home widgets (`BaseDashboardPart` subclasses with `WidgetDiscoveryMetadata`, `MJ: Components` metadata entries, `LoadReferralsDashboardWidgetParts()` retention helper, and unit tests):

  - `PendingOffers` (`BizAppsReferrals.PendingOffersWidget`) — signed-in professional's pending SLA offers
  - `OpsKpis` (`BizAppsReferrals.OpsKpiWidget`) — referral ops KPI strip
  - `SupplyDemandGaps` (`BizAppsReferrals.SupplyDemandGapsWidget`) — practice area × jurisdiction coverage gaps
  - `EscalationQueue` (`BizAppsReferrals.EscalationQueueWidget`) — open & acknowledged SLA escalations
  - `ReciprocityLeaderboard` (`BizAppsReferrals.ReciprocityLeaderboardWidget`) — quarterly reciprocity scorecard
  - `AnalyticsSnapshot` (`BizAppsReferrals.AnalyticsSnapshotWidget`) — period-filtered KPIs and cascade funnel
  - `CredentialVerificationQueue` (`BizAppsReferrals.CredentialVerificationQueueWidget`) — pending professional credential checks
  - `ReferralsFinder` (`BizAppsReferrals.ReferralsFinderWidget`) — embedded verified professional finder

- 3306226: Wave 4B Unified Inbox notifications integration:
  - Ship 3 `MJ: User Notification Types` metadata records (`Referrals: Assignment Offered`, `Referrals: SLA Escalation`, `Referrals: Outcome & Feedback Recorded`) with Edge 10 Unified Inbox fields.
  - Replace raw-SQL unassigned Task INSERT in `BizAppsTasksEscalationNotifier` with `NotificationEngineEscalationNotifier` routing `Referrals: SLA Escalation` cleanly to Referral Coordinators & Admins via `NotificationEngine` (keeping `BizAppsTasks` as a backward-compatible alias).
  - Emit `Referrals: Assignment Offered` (respecting pre-acceptance conflict-check privacy rules) and `Referrals: Outcome & Feedback Recorded` (excluding actor), and stamp `ActionCompletedAt` automatically when assignments or escalations resolve.
  - Add `ReferralAssignmentCardDriver` (L0) and `ReferralAssignmentCardComponent` (Angular) custom notification card with inline Accept (conflict-check attestation required) and Decline (with optional reason / conflict flag).

### Patch Changes

- Updated dependencies [5db2c8e]
- Updated dependencies [8761073]
- Updated dependencies [3306226]
  - @mj-biz-apps/referrals-entities@7.1.0
  - @mj-biz-apps/referrals-core@7.1.0

## 7.0.0

### Major Changes

- b84dd1f: Release v7.0.0 for MemberJunction 6.3 (`6.3.0-edge.4`) directly from `next`, with updated v7.x BizApp dependencies (`common@7.0.2`, `tasks@7.0.0`) and clean-room verified SQL Server & PostgreSQL `Metadata_Sync` migration.

### Minor Changes

- baa10bf: Enterprise elevation for MemberJunction BizApps Referrals:
  - Public-facing embeddable `<mj-referrals-finder>` Angular Element widget for association website embedding with zero `unsafe-eval` and CSP compliance.
  - Domain-agnostic configurable vocabulary service (`VocabularyService`) with presets for Legal, Medical, Accounting, and Consulting.
  - Upgraded `MatchingEngine` to hybrid deterministic compliance filtering + semantic & keyword similarity with explainable match reasons and SLA telemetry.
  - Architectural alignment with `bizapps-orders` and `bizapps-common`: refactored away from hand-maintained custom forms to metadata-driven generated forms with `Layout: 'left-nav'`, authoring rich `BaseFormPanel` hero panels for all 10 entities plus cross-app overview panels for `People`, `Organizations`, and `Users`.
  - Added Executive Referral Network Report Gallery and Verified Member Directory & Credential Explorer.
  - Fixed GraphQL provider transaction resolution in browser client contexts.
- 50bf3e0: Wave 3 Slice 1 (Closed-Loop Intelligence — Schema v1.2.0): SLA escalation, lifecycle completion, and capacity readiness.

  - New entities: `ReferralEscalation`, `ReferralOutcome`, `ProfessionalAvailabilityWindow`, `ReciprocitySnapshot`.
  - Additive escalation/readiness fields on `ReferralTier`, `ReferralRequest`, `ReferralAssignment` (status widened to include `InProgress`/`Completed`), and `ProfessionalProfile`.
  - `CapacityReadinessService`: effective-availability resolution against availability windows, a 5-factor `ReadinessScore`, and urgency-aware SLA deadline computation, now integrated into `MatchingEngine`.
  - `CascadeRoutingService.MarkInProgress` / `CompleteReferral`: transactional lifecycle completion with authorization checks before any writes, idempotent repeat calls, a `CascadeOrder` uniqueness fix, and a 90-day rolling `AverageResponseHours`.
  - New actions: `Referrals.MarkReferralInProgress`, `Referrals.CompleteReferral`, `Referrals.SetAvailabilityWindow`; registered the previously code-only `Referrals.SubmitReferralIntake` action in metadata.
  - 4 new left-rail entity forms in `@mj-biz-apps/referrals-ng`.

- db58162: Wave 3 Slice 4 (Closed-Loop Intelligence UI): Escalation Console, Reciprocity Scorecard, Pro Inbox & Seeker Intake enhancements, hero panels, navigation fixes, and an mjButton/design-token migration pass across every Angular component.

  - Two new `BaseResourceComponent` resources, bringing the Referrals app to 7 `DefaultNavItems`:
    - **Escalation Console** (`ReferralsEscalationConsoleResource`, nav `Escalations`): open escalations grouped by `EscalationLevel` with a live SLA countdown (time-to-breach when a linked assignment deadline exists, elapsed-since-triggered otherwise), KPI tiles (open-by-level, SLA breaches in the last 7 days, exhausted requests), Acknowledge / Resolve (disabled until notes are entered) / Dismiss, admin-only Reopen with an "Expand to parent practice area" toggle for `CascadeExhausted` escalations, an "Ask AI Advisor" action surfacing `RecommendedAction` with an AI/Rules `Source` label parsed from `AIRationaleJSON`, and a linked-Task chip when `LinkedTaskID` is set.
    - **Reciprocity Scorecard** (`ReferralsReciprocityScorecardResource`, nav `Reciprocity`): a quarter selector persisted via `UserInfoEngine`, KPI tiles, and a `ReciprocityIndex`-descending ranked table (Sent/Received/Accepted/Resolved/AcceptanceRate with a token-styled bar/MedianResponseHours/SLA breaches/ReciprocityIndex/AttributedFeeTotal/Readiness) with a Recompute action.
  - Added the missing `Referrals.DismissEscalation` `BaseRemotableOperation` + `BaseAction` pair (mirroring `AcknowledgeEscalation`/`ResolveEscalation`) so the Escalation Console's Dismiss action has a server-side counterpart, plus its `MJ: Action Params` metadata.
  - Pro Inbox: Mark In Progress, a "Complete & Report Outcome" panel (`OutcomeStatus` + fee fields via `CascadeRoutingService.CompleteReferral`, now accepting an optional `FeeAmount`), and an Availability manager (pause/leave/reduce-capacity with date-range validation rejecting `EndsAt <= StartsAt`).
  - Seeker Intake: an urgency selector driving an SLA preview ("Expected first response within ~Xh" from `SLAResponseHours` × `UrgentSLAMultiplier`), per-candidate readiness badges from a batch `ProfessionalProfile` lookup, a client-side "Explain this match" panel surfacing `ExplainableMatchReasons`/`MatchSummary`, and a feedback-assignment list now scoped to the current seeker's email with resolved `DisplayName`s instead of raw professional-profile UUIDs.
  - Ops Telemetry: an Escalations KPI tile linking to the Escalation Console, and the `SupplyDemandMatrix` getter converted to a memoized field recomputed once per `Refresh()`.
  - 3 new hero panels (`ReferralEscalationHeroPanel`, `ReferralOutcomeHeroPanel`, `ProfessionalAvailabilityWindowHeroPanel`) registered alongside the existing 15 `BaseFormComponent` forms and prior hero panels.
  - Bug fixes: `UserReferralsOverviewPanel`/`PersonReferralsOverviewPanel` now navigate via `NavigationService.OpenNavItemByName` instead of `OpenNewEntityRecord`; `PersonReferralsOverviewPanel.RequestCount` is now populated from a batched query instead of always reading `0`; `ReferralRequestHeroPanel` guards its assignment-count `ExtraFilter` with `AssertValidUUID`; `ProfessionalCredentialHeroPanel` now uses only real `HERO_PANEL_STYLES` classes.
  - Full `mjButton`/design-token migration across `packages/Angular/src/lib/**`: zero `class="btn`/`btn-primary`, every `<button>` carries `mjButton`, zero inline `style="..."` attributes, zero `<a>` tags without `href`/`routerLink`, zero raw hex/rgb/hsl color literals, and zero `window.print`/`localStorage` usage.

- 9582613: Initial release of BizApps Referrals ("Find a Lawyer / Find a Pro") Open App across Waves 1-4: schema, matching & SLA cascade engine, hybrid 3-persona Angular UI & BaseFormPanel custom forms, metadata seed, and lifecycle tests.
- 06d967a: Implement canonical MemberJunction Left-Rail `BaseFormComponent`s for all Referrals entities (`Referral Requests`, `Professional Profiles`, `Referral Assignments`, `Conflict Check Parties`, `Practice Areas`, `Jurisdictions`, `Referral Tiers`, `Professional Practice Areas`, `Professional Jurisdictions`, `Referral Feedbacks`) with `mj-record-form-container`, `mj-form-panel-slot`, `mj-collapsible-panel`, `mj-form-field`, and `mj-explorer-entity-data-grid`. Register and export them in `ReferralsModule` and `public-api.ts`. Export `RESOLVER_PATHS` from `@mj-biz-apps/referrals-server` for GraphQL schema discovery, and ensure `SeekerIntakeComponent` action buttons project cleanly into `mj-page-header`.

### Patch Changes

- 96a76ae: Restore `@RegisterClass(BaseFormComponent, ...)` registrations for all 10 Referrals entity forms, fix `proto.hasOwnProperty` runtime error in the standalone `<mj-referrals-finder>` Angular Element bundle (and support case-insensitive `domain` attribute), and register/wire `ReferralsReportGalleryComponent` (`ReferralsReportGalleryResource`) into the Referrals application navigation with domain filtering, semantic match quality, practice area demand, partner payout ledger, and live supply-demand matrix.
- daa4293: Refactor `ReferralsReportGalleryComponent` styles, inline template bars, and match-quality bucket colors to use MemberJunction `--mj-*` design tokens exclusively without hardcoded hex or rgb literals, and add a unit test verifying token usage.
- 359cd9b: Add `ReferralsEngineBase` (`@RegisterForStartup()`) to cache bounded reference taxonomy and configuration entities (`Jurisdictions`, `Practice Areas`, and `Referral Tiers`) with O(1) indexed lookups, `CanRead` permission gating, multi-provider/impersonation-safe `ProviderToUse`, and automatic user/provider change invalidation. Collapse unbatched `RunView` waterfalls across Angular components, Core services, Actions, and EntitiesServer into single `rv.RunViews([...])` batch calls using `ResultType: 'simple'` for read-only loads, and add `CLAUDE.md` / `AGENTS.md` documenting the 5-Rule BizApps Performance & Caching Standard.
- 58ed950: Add missing `MJ: Entity Permissions` (`Developer`, `Integration`, `UI`) for `MJ_BizApps_Referrals: Professional Credentials` in `metadata/entities/.entities.json`, bind `Get Records` and `Get Record` core read actions to the Chief of Staff `Referrals` skill, and fix `Pro Lead Inbox` `.lead-item` flex-column wrapping so cascade offer cards no longer clip horizontally.
- ca49e45: Add responsive mobile layout breakpoints (`@media (max-width: 768px)` and `@media (max-width: 640px)`), horizontal scroll wrappers (`.table-scroll`) for wide data tables, and flex/grid overflow protection (`min-width: 0`, wrapping toolbars/actions, single-column stacking) across BizApps Referrals Angular components, public finder widget, and hero form panels while preserving desktop (`1440×900`) layouts.
- 95e6220: Add world-class root README.md documenting architecture, schema, actions, tri-persona Angular UI, metadata layout, and Open App installation for BizApps Referrals.
- Updated dependencies [4d8e238]
- Updated dependencies [baa10bf]
- Updated dependencies [50bf3e0]
- Updated dependencies [aa3056e]
- Updated dependencies [fa4c303]
- Updated dependencies [db58162]
- Updated dependencies [11d0844]
- Updated dependencies [9582613]
- Updated dependencies [359cd9b]
- Updated dependencies [58ed950]
- Updated dependencies [72c30f1]
- Updated dependencies [c44ea85]
- Updated dependencies [b84dd1f]
- Updated dependencies [af73cfe]
  - @mj-biz-apps/referrals-entities@7.0.0
  - @mj-biz-apps/referrals-core@7.0.0
