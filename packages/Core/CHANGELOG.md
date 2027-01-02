# @mj-biz-apps/referrals-core

## 7.1.0

### Minor Changes

- 3306226: Wave 4B Unified Inbox notifications integration:
  - Ship 3 `MJ: User Notification Types` metadata records (`Referrals: Assignment Offered`, `Referrals: SLA Escalation`, `Referrals: Outcome & Feedback Recorded`) with Edge 10 Unified Inbox fields.
  - Replace raw-SQL unassigned Task INSERT in `BizAppsTasksEscalationNotifier` with `NotificationEngineEscalationNotifier` routing `Referrals: SLA Escalation` cleanly to Referral Coordinators & Admins via `NotificationEngine` (keeping `BizAppsTasks` as a backward-compatible alias).
  - Emit `Referrals: Assignment Offered` (respecting pre-acceptance conflict-check privacy rules) and `Referrals: Outcome & Feedback Recorded` (excluding actor), and stamp `ActionCompletedAt` automatically when assignments or escalations resolve.
  - Add `ReferralAssignmentCardDriver` (L0) and `ReferralAssignmentCardComponent` (Angular) custom notification card with inline Accept (conflict-check attestation required) and Decline (with optional reason / conflict flag).

### Patch Changes

- Updated dependencies [5db2c8e]
- Updated dependencies [8761073]
  - @mj-biz-apps/referrals-entities@7.1.0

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

- aa3056e: Wave 3 Slice 2 (Closed-Loop Intelligence — Schema v1.2.1): escalation engine, dynamic notifiers, reopen, and reciprocity scorecards.

  - Additive escalation-lifecycle fields on `ReferralEscalation` (`DedupKey`, `LinkedTaskID`, `AcknowledgedByPersonID`, `ResolvedByPersonID`, `ResolutionNotes`; `TriggerType` widened to 6 values, `Status` widened to 4), `FeeAmount` on `ReferralOutcome`, full scorecard metrics on `ReciprocitySnapshot` (`AcceptedCount`, `ResolvedCount`, `SLABreachCount`, `AcceptanceRate`, `MedianResponseHours`, `AttributedFeeTotal`, unique per profile/period), and `ReadinessComputedAt` on `ProfessionalProfile`.
  - `SlaEscalationService`: SLA-warning and urgent-unassigned evaluation, idempotent dedup-keyed escalation raising capped at the tier's `MaxEscalationLevel`, and coordinator/admin-gated acknowledge/resolve/dismiss transitions. Dynamic notifiers via `BaseEscalationNotifier` (`None`, `BizAppsTasks` — the latter discovers the sibling BizApps Tasks schema at runtime through `provider.Entities` with no static import).
  - `CascadeRoutingService.ReopenExhaustedRequest`: admin-only reopen of an `Exhausted` request, excluding previously-assigned professionals and optionally expanding to the parent `PracticeArea`, auto-resolving the open `CascadeExhausted` escalation on success.
  - `ReciprocityScorecardService`: `ComputeScorecard` (`ReciprocityIndex = round((Sent+1)/(Accepted+1), 3)`) and `RecomputeSnapshots` batch upsert; `MatchingEngine` can now apply a reciprocity-based match-score boost.
  - New actions: `Referrals.EvaluateEscalations`, `Referrals.AcknowledgeEscalation`, `Referrals.ResolveEscalation`, `Referrals.ReopenExhaustedReferral`, `Referrals.RecomputeReciprocity`, `Referrals.GetReciprocityScorecard`.
  - `ReferralsSlaSweepScheduler.RunOnce` now runs the SLA sweep followed by escalation evaluation and reports `EscalationsRaised`; a second recurring timer drives daily reciprocity recompute. `LoadBizAppsReferralsServer` accepts an `escalationNotifierKey` option (default `BizAppsTasks`, safely falling back to `None` when that notifier isn't registered).

- fa4c303: Wave 3 Slice 3 (Closed-Loop Intelligence - AI Match Rationale & Escalation Advisor): client-safe operation bases, server AI implementation, and prompt/agent metadata.

  - Migration consolidation: folded the former v1.2.1 migration directly into `V202611151000__v1.2.0__SLA_Escalation_Outcomes_And_Readiness` (both dialects) so there is exactly one migration per dialect, per Spec SS2.1. Added `ReferralEscalation.AIRationaleJSON`.
  - `packages/Core/src/operations/ai-operations.ts`: client-safe `ExplainMatchOperationBase` and `RecommendEscalationOperationBase` (`BaseRemotableOperation` subclasses declaring only `OperationKey` and typed input/output, no server implementation). `@mj-biz-apps/referrals-core` continues to declare zero `@memberjunction/ai-*` dependencies.
  - `packages/Actions/src/ai/`: `IReferralPromptExecutor` / `MJReferralPromptExecutor` (thin wrapper over `AIPromptRunner` + `AIEngineBase` prompt lookup by name) and `ReferralAIRationaleService`:
    - `BuildRationaleContext` passes the AI advisor only practice area/jurisdiction names, urgency, tier, conflict-party counts per role, and each candidate's match score/breakdown/explainable reasons/readiness/reciprocity - never seeker PII, matter text, or party names.
    - `ExplainMatch` persists a `{Source, Summary, Rationale, Risks[], GeneratedAt}` rationale onto every `Offered`/`Queued` `ReferralAssignment`, dropping any AI entry whose ID isn't in the candidate set and falling back to a deterministic rationale built from `ExplainableMatchReasons` whenever the AI output is missing/invalid; never throws.
    - `RecommendEscalationAction` persists a validated `RecommendedAction` + rationale on the escalation, skips the AI call when a rationale already exists (unless `Force`), and never mutates `Status`, `EscalationLevel`, `CascadeOrder`, or any assignment row.
  - New actions: `Referrals.ExplainMatch`, `Referrals.RecommendEscalationAction`, registered as both `BaseRemotableOperation` and `BaseAction` subclasses.
  - New prompts `Referrals Match Rationale` and `Referrals Escalation Advisor`; new Loop agent `Referrals Escalation Advisor` linked to the escalation/reciprocity/explain actions; Wave 3 lifecycle/reopen actions linked to the existing `Referrals Triage & Concierge` agent.
  - `@memberjunction/ai-prompts`, `@memberjunction/ai-core-plus`, `@memberjunction/ai-engine-base` pinned to `6.2.1` in `packages/Actions/package.json` only.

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

### Patch Changes

- 359cd9b: Add `ReferralsEngineBase` (`@RegisterForStartup()`) to cache bounded reference taxonomy and configuration entities (`Jurisdictions`, `Practice Areas`, and `Referral Tiers`) with O(1) indexed lookups, `CanRead` permission gating, multi-provider/impersonation-safe `ProviderToUse`, and automatic user/provider change invalidation. Collapse unbatched `RunView` waterfalls across Angular components, Core services, Actions, and EntitiesServer into single `rv.RunViews([...])` batch calls using `ResultType: 'simple'` for read-only loads, and add `CLAUDE.md` / `AGENTS.md` documenting the 5-Rule BizApps Performance & Caching Standard.
- af73cfe: Replace Node-only `@memberjunction/health` `RouteScrubber` import in `ReferralTelemetry.ts` with a browser-safe `ScrubRoute` helper, add explicit `@Field(() => ...)` GraphQL type thunks for nullable input fields in `__mj_BizAppsReferrals.ts`, and update synced metadata primary keys.
- Updated dependencies [4d8e238]
- Updated dependencies [50bf3e0]
- Updated dependencies [aa3056e]
- Updated dependencies [fa4c303]
- Updated dependencies [11d0844]
- Updated dependencies [9582613]
- Updated dependencies [359cd9b]
- Updated dependencies [58ed950]
- Updated dependencies [72c30f1]
- Updated dependencies [c44ea85]
- Updated dependencies [b84dd1f]
  - @mj-biz-apps/referrals-entities@7.0.0
