# @mj-biz-apps/referrals-entities

## 7.1.0

### Minor Changes

- 5db2c8e: Add 5 Layer 2 built-in Data Explorer views under `metadata/user-views/.builtin-views.json` with paired read-only `UI`-role permissions in `metadata/resource-permissions/.builtin-views-permissions.json` and documentation in `docs/BUILT_IN_VIEWS.md`:

  - **Referral Requests — Cascade Triage Board** (`Kanban` with SLA Tier swimlanes)
  - **Referral Requests — Matter Operations & Conflict Console** (Master-Detail `Grid` with live `referrals-request-hero` Form Contribution)
  - **Professional Profiles — Verified Specialist Directory** (`Cards` + Master-Detail Grid with live `referrals-profile-hero` Form Contribution)
  - **Referral Assignments — Conflict & Cascade Conversion Matrix** (`Pivot` with Data Bars)
  - **Practice Areas — Specialty Taxonomy Tree** (`Hierarchy` + Recursive Self-Hierarchy Grid)

- 8761073: Add explicit `primaryKey.ID` values to Referrals catalog and action-parameter metadata records (`practice-areas`, `jurisdictions`, `referral-tiers`, and `actions`) so `mj sync push --ci` is idempotent across fresh SQL Server and PostgreSQL deployments, and add dual-DBMS CI integration suite coverage.

## 7.0.0

### Major Changes

- b84dd1f: Release v7.0.0 for MemberJunction 6.3 (`6.3.0-edge.4`) directly from `next`, with updated v7.x BizApp dependencies (`common@7.0.2`, `tasks@7.0.0`) and clean-room verified SQL Server & PostgreSQL `Metadata_Sync` migration.

### Minor Changes

- 4d8e238: Set Referrals application metadata to `DefaultForNewUser: false` and `DefaultSequence: 580`, and add declarative disablement (`Status: "Disabled"`, `DefaultForNewUser: false`) for the CodeGen-generated `__mj_BizAppsReferrals` schema-container application.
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

- 11d0844: Use `${mjSchema}` placeholder instead of `${flyway:defaultSchema}` for core `__mj` table references across Referrals migrations so fresh `mj app install` under `__mj_BizAppsReferrals` succeeds.
- 9582613: Initial release of BizApps Referrals ("Find a Lawyer / Find a Pro") Open App across Waves 1-4: schema, matching & SLA cascade engine, hybrid 3-persona Angular UI & BaseFormPanel custom forms, metadata seed, and lifecycle tests.
- 58ed950: Add missing `MJ: Entity Permissions` (`Developer`, `Integration`, `UI`) for `MJ_BizApps_Referrals: Professional Credentials` in `metadata/entities/.entities.json`, bind `Get Records` and `Get Record` core read actions to the Chief of Staff `Referrals` skill, and fix `Pro Lead Inbox` `.lead-item` flex-column wrapping so cascade offer cards no longer clip horizontally.
- 72c30f1: Regenerate Wave 3 views, CRUD stored procedures (`vwReferralTiers`, `spCreateReferralTier`, `spUpdateReferralTier`, and companion Wave 3 entities), and missing `EntityField` / `EntityUniqueKey` / `EntityFieldValue` / `EntityRelationship` metadata via `V202611281915`, and replace the unescaped `&` in the `Referrals Triage & Concierge` agent prompt `@lookup:` with a deterministic ID lookup (`@lookup:MJ: AI Prompts.ID=A4000001-0000-0000-0000-000000000001`).
- c44ea85: Add `entities` to `metadata/.mj-sync.json` `directoryOrder` alongside release-line CI infrastructure.

### Patch Changes

- 359cd9b: Add `ReferralsEngineBase` (`@RegisterForStartup()`) to cache bounded reference taxonomy and configuration entities (`Jurisdictions`, `Practice Areas`, and `Referral Tiers`) with O(1) indexed lookups, `CanRead` permission gating, multi-provider/impersonation-safe `ProviderToUse`, and automatic user/provider change invalidation. Collapse unbatched `RunView` waterfalls across Angular components, Core services, Actions, and EntitiesServer into single `rv.RunViews([...])` batch calls using `ResultType: 'simple'` for read-only loads, and add `CLAUDE.md` / `AGENTS.md` documenting the 5-Rule BizApps Performance & Caching Standard.
