---
"@mj-biz-apps/referrals-core": minor
"@mj-biz-apps/referrals-entities-server": minor
"@mj-biz-apps/referrals-actions": minor
"@mj-biz-apps/referrals-server": minor
"@mj-biz-apps/referrals-ng": minor
---

Wave 4B Unified Inbox notifications integration:
- Ship 3 `MJ: User Notification Types` metadata records (`Referrals: Assignment Offered`, `Referrals: SLA Escalation`, `Referrals: Outcome & Feedback Recorded`) with Edge 10 Unified Inbox fields.
- Replace raw-SQL unassigned Task INSERT in `BizAppsTasksEscalationNotifier` with `NotificationEngineEscalationNotifier` routing `Referrals: SLA Escalation` cleanly to Referral Coordinators & Admins via `NotificationEngine` (keeping `BizAppsTasks` as a backward-compatible alias).
- Emit `Referrals: Assignment Offered` (respecting pre-acceptance conflict-check privacy rules) and `Referrals: Outcome & Feedback Recorded` (excluding actor), and stamp `ActionCompletedAt` automatically when assignments or escalations resolve.
- Add `ReferralAssignmentCardDriver` (L0) and `ReferralAssignmentCardComponent` (Angular) custom notification card with inline Accept (conflict-check attestation required) and Decline (with optional reason / conflict flag).
