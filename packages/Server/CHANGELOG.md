# @mj-biz-apps/referrals-server

## 7.1.0

### Minor Changes

- 3306226: Wave 4B Unified Inbox notifications integration:
  - Ship 3 `MJ: User Notification Types` metadata records (`Referrals: Assignment Offered`, `Referrals: SLA Escalation`, `Referrals: Outcome & Feedback Recorded`) with Edge 10 Unified Inbox fields.
  - Replace raw-SQL unassigned Task INSERT in `BizAppsTasksEscalationNotifier` with `NotificationEngineEscalationNotifier` routing `Referrals: SLA Escalation` cleanly to Referral Coordinators & Admins via `NotificationEngine` (keeping `BizAppsTasks` as a backward-compatible alias).
  - Emit `Referrals: Assignment Offered` (respecting pre-acceptance conflict-check privacy rules) and `Referrals: Outcome & Feedback Recorded` (excluding actor), and stamp `ActionCompletedAt` automatically when assignments or escalations resolve.
  - Add `ReferralAssignmentCardDriver` (L0) and `ReferralAssignmentCardComponent` (Angular) custom notification card with inline Accept (conflict-check attestation required) and Decline (with optional reason / conflict flag).

### Patch Changes

- Updated dependencies [5db2c8e]
- Updated dependencies [02b2435]
- Updated dependencies [8761073]
- Updated dependencies [3306226]
  - @mj-biz-apps/referrals-entities@7.1.0
  - @mj-biz-apps/referrals-actions@7.1.0
  - @mj-biz-apps/referrals-core@7.1.0
  - @mj-biz-apps/referrals-entities-server@7.1.0

## 7.0.0

### Major Changes

- b84dd1f: Release v7.0.0 for MemberJunction 6.3 (`6.3.0-edge.4`) directly from `next`, with updated v7.x BizApp dependencies (`common@7.0.2`, `tasks@7.0.0`) and clean-room verified SQL Server & PostgreSQL `Metadata_Sync` migration.

### Minor Changes

- 50bf3e0: Wave 3 Slice 1 (Closed-Loop Intelligence — Schema v1.2.0): SLA escalation, lifecycle completion, and capacity readiness.

  - New entities: `ReferralEscalation`, `ReferralOutcome`, `ProfessionalAvailabilityWindow`, `ReciprocitySnapshot`.
  - Additive escalation/readiness fields on `ReferralTier`, `ReferralRequest`, `ReferralAssignment` (status widened to include `InProgress`/`Completed`), and `ProfessionalProfile`.
  - `CapacityReadinessService`: effective-availability resolution against availability windows, a 5-factor `ReadinessScore`, and urgency-aware SLA deadline computation, now integrated into `MatchingEngine`.
  - `CascadeRoutingService.MarkInProgress` / `CompleteReferral`: transactional lifecycle completion with authorization checks before any writes, idempotent repeat calls, a `CascadeOrder` uniqueness fix, and a 90-day rolling `AverageResponseHours`.
  - New actions: `Referrals.MarkReferralInProgress`, `Referrals.CompleteReferral`, `Referrals.SetAvailabilityWindow`; registered the previously code-only `Referrals.SubmitReferralIntake` action in metadata.
  - 4 new left-rail entity forms in `@mj-biz-apps/referrals-ng`.

- aa3056e: Wave 3 Slice 2 (Closed-Loop Intelligence — Schema v1.2.1): escalation engine, dynamic notifiers, reopen, and reciprocity scorecards.

  - Additive escalation-lifecycle fields on `ReferralEscalation` (`DedupKey`, `LinkedTaskID`, `AcknowledgedByPersonID`, `ResolvedByPersonID`, `ResolutionNotes`; `TriggerType` widened to 6 values, `Status` widened to 4), `FeeAmount` on `ReferralOutcome`, full scorecard metrics on `ReciprocitySnapshot` (`AcceptedCount`, `ResolvedCount`, `SLABreachCount`, `AcceptanceRate`, `MedianResponseHours`, `AttributedFeeTotal`, unique per profile/period), and `ReadinessComputedAt` on `ProfessionalProfile`.
  - `SlaEscalationService`: SLA-warning and urgent-unassigned evaluation, idempotent dedup-keyed escalation raising capped at the tier's `MaxEscalationLevel`, and coordinator/admin-gated acknowledge/resolve/dismiss transitions. Dynamic notifiers via `BaseEscalationNotifier` (`None`, `BizAppsTasks` — the latter discovers the sibling BizApps Tasks schema at runtime through `provider.Entities` with no static import).
  - `CascadeRoutingService.ReopenExhaustedRequest`: admin-only reopen of an `Exhausted` request, excluding previously-assigned professionals and optionally expanding to the parent `PracticeArea`, auto-resolving the open `CascadeExhausted` escalation on success.
  - `ReciprocityScorecardService`: `ComputeScorecard` (`ReciprocityIndex = round((Sent+1)/(Accepted+1), 3)`) and `RecomputeSnapshots` batch upsert; `MatchingEngine` can now apply a reciprocity-based match-score boost.
  - New actions: `Referrals.EvaluateEscalations`, `Referrals.AcknowledgeEscalation`, `Referrals.ResolveEscalation`, `Referrals.ReopenExhaustedReferral`, `Referrals.RecomputeReciprocity`, `Referrals.GetReciprocityScorecard`.
  - `ReferralsSlaSweepScheduler.RunOnce` now runs the SLA sweep followed by escalation evaluation and reports `EscalationsRaised`; a second recurring timer drives daily reciprocity recompute. `LoadBizAppsReferralsServer` accepts an `escalationNotifierKey` option (default `BizAppsTasks`, safely falling back to `None` when that notifier isn't registered).

- 9582613: Initial release of BizApps Referrals ("Find a Lawyer / Find a Pro") Open App across Waves 1-4: schema, matching & SLA cascade engine, hybrid 3-persona Angular UI & BaseFormPanel custom forms, metadata seed, and lifecycle tests.

### Patch Changes

- baa10bf: Enterprise elevation for MemberJunction BizApps Referrals:
  - Public-facing embeddable `<mj-referrals-finder>` Angular Element widget for association website embedding with zero `unsafe-eval` and CSP compliance.
  - Domain-agnostic configurable vocabulary service (`VocabularyService`) with presets for Legal, Medical, Accounting, and Consulting.
  - Upgraded `MatchingEngine` to hybrid deterministic compliance filtering + semantic & keyword similarity with explainable match reasons and SLA telemetry.
  - Architectural alignment with `bizapps-orders` and `bizapps-common`: refactored away from hand-maintained custom forms to metadata-driven generated forms with `Layout: 'left-nav'`, authoring rich `BaseFormPanel` hero panels for all 10 entities plus cross-app overview panels for `People`, `Organizations`, and `Users`.
  - Added Executive Referral Network Report Gallery and Verified Member Directory & Credential Explorer.
  - Fixed GraphQL provider transaction resolution in browser client contexts.
- 359cd9b: Add `ReferralsEngineBase` (`@RegisterForStartup()`) to cache bounded reference taxonomy and configuration entities (`Jurisdictions`, `Practice Areas`, and `Referral Tiers`) with O(1) indexed lookups, `CanRead` permission gating, multi-provider/impersonation-safe `ProviderToUse`, and automatic user/provider change invalidation. Collapse unbatched `RunView` waterfalls across Angular components, Core services, Actions, and EntitiesServer into single `rv.RunViews([...])` batch calls using `ResultType: 'simple'` for read-only loads, and add `CLAUDE.md` / `AGENTS.md` documenting the 5-Rule BizApps Performance & Caching Standard.
- 06d967a: Implement canonical MemberJunction Left-Rail `BaseFormComponent`s for all Referrals entities (`Referral Requests`, `Professional Profiles`, `Referral Assignments`, `Conflict Check Parties`, `Practice Areas`, `Jurisdictions`, `Referral Tiers`, `Professional Practice Areas`, `Professional Jurisdictions`, `Referral Feedbacks`) with `mj-record-form-container`, `mj-form-panel-slot`, `mj-collapsible-panel`, `mj-form-field`, and `mj-explorer-entity-data-grid`. Register and export them in `ReferralsModule` and `public-api.ts`. Export `RESOLVER_PATHS` from `@mj-biz-apps/referrals-server` for GraphQL schema discovery, and ensure `SeekerIntakeComponent` action buttons project cleanly into `mj-page-header`.
- af73cfe: Replace Node-only `@memberjunction/health` `RouteScrubber` import in `ReferralTelemetry.ts` with a browser-safe `ScrubRoute` helper, add explicit `@Field(() => ...)` GraphQL type thunks for nullable input fields in `__mj_BizAppsReferrals.ts`, and update synced metadata primary keys.
- 95e6220: Add world-class root README.md documenting architecture, schema, actions, tri-persona Angular UI, metadata layout, and Open App installation for BizApps Referrals.
- Updated dependencies [ee0b70a]
- Updated dependencies [4d8e238]
- Updated dependencies [baa10bf]
- Updated dependencies [50bf3e0]
- Updated dependencies [aa3056e]
- Updated dependencies [fa4c303]
- Updated dependencies [db58162]
- Updated dependencies [11d0844]
- Updated dependencies [9582613]
- Updated dependencies [359cd9b]
- Updated dependencies [9056ce0]
- Updated dependencies [58ed950]
- Updated dependencies [72c30f1]
- Updated dependencies [c44ea85]
- Updated dependencies [b84dd1f]
- Updated dependencies [af73cfe]
  - @mj-biz-apps/referrals-actions@7.0.0
  - @mj-biz-apps/referrals-entities@7.0.0
  - @mj-biz-apps/referrals-core@7.0.0
  - @mj-biz-apps/referrals-entities-server@7.0.0
