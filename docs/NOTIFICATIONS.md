# BizApps Referrals — Unified Inbox Notifications

BizApps Referrals integrates with MemberJunction's Unified Inbox (`@memberjunction/notifications` `NotificationEngine`) for high-signal professional referral offers, SLA escalations, and closed-loop outcome/feedback alerts.

All durable user notifications are routed exclusively through `NotificationEngine.Instance.SendNotification(...)` (never via direct `GetEntityObject('MJ: User Notifications')` or `NewEntity('MJ: User Notifications')` writes).

---

## Notification Types (`MJ: User Notification Types`)

Metadata source: [`metadata/notification-types/.referrals-notification-types.json`](../metadata/notification-types/.referrals-notification-types.json) (registered in [`metadata/.mj-sync.json`](../metadata/.mj-sync.json) `directoryOrder`).

| Type Name | Metadata ID | Trigger Event | Recipients | Default Priority (Legacy) | Needs Action | Default Channels | Icon & Color | Card Driver |
|---|---|---|---|---|---|---|---|---|
| `Referrals: Assignment Offered` | `E4A10001-4B20-4C10-8A01-100000000001` | `ReferralAssignment` offered during routing (`RouteReferralRequest`), cascade promotion (`AdvanceCascade`), exhausted reopen (`ReopenExhaustedRequest`), or direct `Offered` entity save | Offered professional's linked MJ User (`ProfessionalProfile.UserID`, falling back to `MJ_BizApps_Common: People.LinkedUserID`) | `High` (`5`) | `true` | In-App: `true`, Email: `true`, SMS: `false` | `fa-user-tie` / `#0076B6` | `ReferralAssignmentCard` |
| `Referrals: SLA Escalation` | `E4A10002-4B20-4C10-8A02-100000000002` | `ReferralEscalation` raised (`SLAWarning`, `SLABreach`, `UrgentUnassigned`, `CascadeExhausted`, `ManualOverride`) via `SlaEscalationService.RaiseEscalation` | All active Referral Coordinators & Administrators resolved from `MJ: User Roles` / `MJ: Users` | `High` (`5`) | `true` | In-App: `true`, Email: `true`, SMS: `false` | `fa-triangle-exclamation` / `#C62828` | Standard |
| `Referrals: Outcome & Feedback Recorded` | `E4A10003-4B20-4C10-8A03-100000000003` | `ReferralOutcome` created (`CompleteReferral` or direct save) or `ReferralFeedback` submitted (`SubmitReferralFeedback` or direct save) | Referring professional (`ReferralRequest.ReferringProfessionalID`) and Referral Coordinators/Admins, **excluding the acting user** | `Low` (`20`) | `false` | In-App: `true`, Email: `false`, SMS: `false` | `fa-star` / `#2E7D32` | Standard |

All three types set `WrapInBrandKit: true`, `AllowUserPreference: true`, and `AutoExpireDays: 30`.

---

## Raw-SQL Tasks Hook Fix (`NotificationEngineEscalationNotifier`)

Previously, `BizAppsTasksEscalationNotifier` in [`packages/Core/src/SlaEscalationService.ts`](../packages/Core/src/SlaEscalationService.ts) executed a raw parameterized `INSERT` into `MJ_BizApps_Tasks: Tasks` with no assignee, bypassing `TaskNotificationHandler` and causing either silent drops or duplicate alerts.

Wave 4B replaces that raw-SQL Tasks bridge with **`NotificationEngineEscalationNotifier`** (`@RegisterClass(BaseEscalationNotifier, 'NotificationEngine')`):

- Routes `Referrals: SLA Escalation` cleanly to all active Referral Coordinators and Administrators via `ReferralsNotificationService.NotifySlaEscalation(...)` -> `NotificationEngine.Instance.SendNotification(...)`.
- **`BizAppsTasksEscalationNotifier`** (`@RegisterClass(BaseEscalationNotifier, 'BizAppsTasks')`) is preserved as a backward-compatible alias that delegates directly to `NotificationEngineEscalationNotifier` with **zero** raw-SQL Task writes (`LinkedTaskID: null`).
- Default `notifierKey` in `SlaEscalationService.EvaluateEscalations`, `SlaEscalationService.RaiseEscalation`, `EvaluateEscalationsOperation/Action`, `ReferralsSlaSweepScheduler`, and `LoadBizAppsReferralsServer` is `'NotificationEngine'`.

---

## Custom Notification Card: `ReferralAssignmentCard`

`Referrals: Assignment Offered` renders with the custom **`ReferralAssignmentCard`** (both pure L0 driver and Angular component):

- **L0 Driver:** [`ReferralAssignmentCardDriver`](../packages/Core/src/notifications/ReferralAssignmentCardDriver.ts) (`DriverKey = 'ReferralAssignmentCard'`) implements the Edge 10 `BaseNotificationCardDriver` contract (`CanRender`, `BuildCardModel`, `ResolveAction` supporting `accept`, `decline`, `open-target`, `mark-done`, `mark-read`) and exports `RegisterReferralAssignmentCardDriver(registry)`.
- **Angular Component:** [`ReferralAssignmentCardComponent`](../packages/Angular/src/lib/notifications/referral-assignment-card.component.ts) implements the Edge 10 `BaseNotificationCardComponent` contract and exports `RegisterReferralAssignmentNotificationCard()` (invoked automatically by `LoadBizAppsReferralsClient()`).
- **Inline Actions & Conflict-Check Attestation:**
  - **Accept** requires explicit user attestation via the conflict-check checkbox (`"I confirm I have reviewed the client and conflict-check parties and have no conflict of interest."`). The Angular card, the L0 driver (`ResolveAction`), `RespondToReferralOperation` (Agent/MCP), `RespondToReferralAction`, and the core `CascadeRoutingService.RespondToAssignment` chokepoint all strictly require `ConflictCheckAttested === true` before accepting, enforce live server-side `ConflictScreeningService.ScreenCandidate(...)` re-screening, strip any caller-supplied `[ConflictCheckAttested]` tokens (including nested constructions) across all response actions, and append the server-verified `[ConflictCheckAttested]` marker on Accept.
  - **Decline** expands an inline form with an optional decline reason and an optional `"Flag as conflict of interest"` toggle (`Action: 'Decline'` vs `'ConflictReject'`).
  - **Authoritative Server Execution:** Invokes the server-side `Referrals.RespondToReferral` `BaseRemotableOperation` (`RespondToReferralOperationBase` -> `RespondToReferralOperation` -> `CascadeRoutingService.RespondToAssignment`) exclusively (never falling back to non-atomic browser entity mutations), enforcing professional/admin authorization, conditional SQL state claiming, live conflict re-screening, capacity checks, cascade advancement, and server-side `ActionCompletedAt` stamping.
  - On server success, the card disables buttons immediately, displays a resolved banner, and emits `MarkReadChange`, `MarkDone`, and `ActionCompleted`.

### Conflict-Check & Privacy Invariant

Pre-acceptance offer payloads (`ResourceConfiguration` on `Referrals: Assignment Offered`) include only the fields required for conflict screening and triage:

- `assignmentId`, `referralId`, `requestNumber`, `matterTitle`, `referralSummary` (bounded in-app preview), `practiceArea`, `jurisdiction`, `urgencyLevel`, `conflictStatus` (defaults fail-closed to `'Pending'` if missing), `conflictParties` (party names/roles/organizations), `expiresAt`, `cascadeOrder`, `matchScore`, and `clientInfo` (`clientName`, `companyName`, `requiresProBono`, `contactRedactedUntilAccepted: true`).
- Direct seeker contact PII (**`SeekerEmail`** and **`SeekerPhone`**) is **never** included in offer notifications or email payloads prior to conflict clearance and acceptance.
- Outbound email subject (`title`) and body (`message`) omit seeker-authored free text (`MatterTitle`, `MatterSummary`) and escalation free-text notes, directing the recipient to the Unified Inbox / Escalation Console so confidential free text never leaks over email.

---

## `ActionCompletedAt` Auto-Completion Hooks

Every notification type with `DefaultNeedsAction: true` has matching server-side auto-completion sync via `ReferralsNotificationService.StampNotificationsActionCompleted(...)`:

| Notification Type | `ResourceRecordID` | Triggering Transitions | Implementation |
|---|---|---|---|
| `Referrals: Assignment Offered` | `ReferralAssignment.ID` | Accepted, Declined, ConflictRejected (`RespondToAssignment`); Expired (`SweepExpiredSLAs`); Reassigned / Withdrawn / direct status transition out of `Offered` (`ReferralAssignmentServerEntity.Save`) | [`CascadeRoutingService.ts`](../packages/Core/src/CascadeRoutingService.ts), [`packages/EntitiesServer/src/index.ts`](../packages/EntitiesServer/src/index.ts) |
| `Referrals: SLA Escalation` | `ReferralEscalation.ID` | Acknowledged, Resolved, Dismissed (`SlaEscalationService.AcknowledgeEscalation` / `ResolveEscalation` / `DismissEscalation` or direct `ReferralEscalationServerEntity.Save`) | [`SlaEscalationService.ts`](../packages/Core/src/SlaEscalationService.ts), [`packages/EntitiesServer/src/index.ts`](../packages/EntitiesServer/src/index.ts) |

`StampNotificationsActionCompleted` queries `MJ: User Notifications` via `RunView` (`ResultType: 'entity_object'`) under the server system user (so multi-recipient notifications such as SLA escalations are stamped across all coordinators) with `ResourceRecordID = '<UUID>' AND NotificationTypeID = '<TypeUUID>' AND ActionCompletedAt IS NULL`, sets `ActionCompletedAt`, and saves each open row. When `RespondToAssignment` encounters an already-resolved or SLA-expired assignment, it stamps lingering offer notifications **outside** the rolled-back domain transaction so the self-heal persists cleanly. It fails gracefully (including on pre-Edge-10 schemas lacking `ActionCompletedAt`) and never interrupts the primary domain transaction.

---

## Deduplication & Boundary Rules

1. **Post-Commit Delivery & Async-Local Scope Deduplication:** Domain services (`CascadeRoutingService`, `SlaEscalationService`, `ReferralCredentialService`) emit all notifications (offers, SLA escalations, outcomes, feedback) strictly **after** transaction commit and isolate service-managed entity saves using `AsyncLocalStorage` (`ReferralsNotificationService.WithManagedScope(...)`) so server entity hooks in `packages/EntitiesServer` never double-emit while concurrent requests remain isolated.
2. **System-User Privileged Delivery & Actor Exclusion:** Cross-user recipient lookups, `NotificationEngine` delivery, and multi-recipient `ActionCompletedAt` stamping execute under the server system user registered by `LoadBizAppsReferralsServer`, while `Referrals: Outcome & Feedback Recorded` excludes the acting user (`contextUser.ID`) to prevent self-notifications.
3. **Transient UI Toast Boundary:** Ephemeral client feedback toasts in dashboard widgets ([`ReferralsDashboardWidgetPartBase.NotifyHost`](../packages/Angular/src/lib/widgets/referrals-widget-part-base.ts) via `SharedService.Instance.CreateSimpleNotification`) remain transient UI toasts and are never persisted to `MJ: User Notifications`.
4. **Tasks & External Communications Boundary:** BizApps Referrals no longer creates raw-SQL Tasks for escalation alerts, does not duplicate Wave 1 Agent Request notifications, and delegates all external email/SMS formatting and delivery to `NotificationEngine` (which orchestrates `CommunicationEngine` and Brand Kit wrapping).

---

## Source File Reference

- Notification types metadata: [`metadata/notification-types/.referrals-notification-types.json`](../metadata/notification-types/.referrals-notification-types.json)
- Notification metadata sync config: [`metadata/notification-types/.mj-sync.json`](../metadata/notification-types/.mj-sync.json)
- Root metadata push order: [`metadata/.mj-sync.json`](../metadata/.mj-sync.json)
- Core notification service & `ActionCompletedAt` sync: [`packages/Core/src/notifications/ReferralsNotificationService.ts`](../packages/Core/src/notifications/ReferralsNotificationService.ts)
- L0 card driver & Edge 10 card types: [`packages/Core/src/notifications/ReferralAssignmentCardDriver.ts`](../packages/Core/src/notifications/ReferralAssignmentCardDriver.ts), [`packages/Core/src/notifications/notification-card-types.ts`](../packages/Core/src/notifications/notification-card-types.ts)
- Client-safe remote op declaration: [`packages/Core/src/operations/respond-operations.ts`](../packages/Core/src/operations/respond-operations.ts)
- Escalation notifier & hooks: [`packages/Core/src/SlaEscalationService.ts`](../packages/Core/src/SlaEscalationService.ts)
- Cascade offer & completion hooks: [`packages/Core/src/CascadeRoutingService.ts`](../packages/Core/src/CascadeRoutingService.ts)
- Feedback notification hook: [`packages/Core/src/CredentialVerification.ts`](../packages/Core/src/CredentialVerification.ts)
- Server `NotificationEngine` transport & entity hooks: [`packages/EntitiesServer/src/NotificationEngineTransport.ts`](../packages/EntitiesServer/src/NotificationEngineTransport.ts), [`packages/EntitiesServer/src/index.ts`](../packages/EntitiesServer/src/index.ts)
- Server actions & scheduler defaults: [`packages/Actions/src/index.ts`](../packages/Actions/src/index.ts), [`packages/Actions/src/escalation-actions.ts`](../packages/Actions/src/escalation-actions.ts), [`packages/Server/src/SweepScheduler.ts`](../packages/Server/src/SweepScheduler.ts), [`packages/Server/src/index.ts`](../packages/Server/src/index.ts)
- Angular custom notification card: [`packages/Angular/src/lib/notifications/referral-assignment-card.component.ts`](../packages/Angular/src/lib/notifications/referral-assignment-card.component.ts)
