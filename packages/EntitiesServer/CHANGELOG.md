# @mj-biz-apps/referrals-entities-server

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
- Updated dependencies [3306226]
  - @mj-biz-apps/referrals-entities@7.1.0
  - @mj-biz-apps/referrals-core@7.1.0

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

- 9582613: Initial release of BizApps Referrals ("Find a Lawyer / Find a Pro") Open App across Waves 1-4: schema, matching & SLA cascade engine, hybrid 3-persona Angular UI & BaseFormPanel custom forms, metadata seed, and lifecycle tests.
- 9056ce0: Onboard Referrals (12 scoped business entities) to the MJ Core Cross-Entity Record Access & Hierarchy RLS Framework (Slice 7A): declarative `MJ: Entity Access Policies`, dual-DB SQL Server & PostgreSQL projection triggers and atomic backfill-before-flip migrations, and `Native / Native` RLS filters leaving zero entities in `'LegacyRowFilter'`.

### Patch Changes

- 359cd9b: Add `ReferralsEngineBase` (`@RegisterForStartup()`) to cache bounded reference taxonomy and configuration entities (`Jurisdictions`, `Practice Areas`, and `Referral Tiers`) with O(1) indexed lookups, `CanRead` permission gating, multi-provider/impersonation-safe `ProviderToUse`, and automatic user/provider change invalidation. Collapse unbatched `RunView` waterfalls across Angular components, Core services, Actions, and EntitiesServer into single `rv.RunViews([...])` batch calls using `ResultType: 'simple'` for read-only loads, and add `CLAUDE.md` / `AGENTS.md` documenting the 5-Rule BizApps Performance & Caching Standard.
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
