import {
  BaseEntity,
  IMetadataProvider,
  IRunViewProvider,
  LogError,
  Metadata,
  RunView,
  UserInfo,
} from '@memberjunction/core';
import { MJGlobal } from '@memberjunction/global';
import {
  ConflictCheckPartyEntity,
  ProfessionalProfileEntity,
  ReferralAssignmentEntity,
  ReferralEscalationEntity,
  ReferralRequestEntity,
  ReferralsEngineBase,
} from '@mj-biz-apps/referrals-entities';
import { ReferralTelemetry } from '../ReferralTelemetry.js';
import {
  AssertValidUUID,
  EscapeSqlLiteral,
  REFERRALS_NOTIFICATION_COORDINATOR_ROLES,
  UUIDsEqual,
} from '../validation.js';
import {
  REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
  REFERRALS_ASSIGNMENT_OFFERED_TYPE_NAME,
} from './ReferralAssignmentCardDriver.js';
import type {
  NotificationJsonValue,
  NotificationPayloadMap,
  NotificationPriority,
  ReferralAssignmentCardPayload,
  ReferralAssignmentConflictPartySummary,
} from './notification-card-types.js';

export const REFERRALS_APPLICATION_ID = 'D1000001-0000-0000-0000-000000000001';

const ACTION_COMPLETED_AT_FIELD = 'ActionCompletedAt';
const NOTIFICATION_TYPE_FIELD = 'NotificationType';

export const REFERRALS_NOTIFICATION_TYPES = {
  ASSIGNMENT_OFFERED: REFERRALS_ASSIGNMENT_OFFERED_TYPE_NAME,
  SLA_ESCALATION: 'Referrals: SLA Escalation',
  OUTCOME_FEEDBACK_RECORDED: 'Referrals: Outcome & Feedback Recorded',
} as const;

export const REFERRALS_NOTIFICATION_TYPE_IDS = {
  ASSIGNMENT_OFFERED: 'E4A10001-4B20-4C10-8A01-100000000001',
  SLA_ESCALATION: 'E4A10002-4B20-4C10-8A02-100000000002',
  OUTCOME_FEEDBACK_RECORDED: 'E4A10003-4B20-4C10-8A03-100000000003',
} as const;

export interface DeliveryChannelsConfig {
  inApp: boolean;
  email: boolean;
  sms: boolean;
}

/**
 * Edge-10-compatible parameter contract matching `@memberjunction/notifications`'s
 * `SendNotificationParams`. Compiles cleanly against `6.3.0-edge.4`..`edge.8` while
 * passing Edge 10 Unified Inbox fields natively at runtime.
 *
 * NOTE: `resourceConfiguration` is passed as a plain object (NOT pre-stringified JSON)
 * because `NotificationEngine.createInAppNotification` calls `JSON.stringify` itself.
 */
export interface SendReferralsNotificationParams {
  userId: string;
  typeNameOrId: string;
  title: string;
  message: string;
  resourceTypeId?: string;
  resourceRecordId?: string;
  resourceConfiguration?: NotificationPayloadMap;
  templateData?: NotificationPayloadMap;
  forceDeliveryChannels?: DeliveryChannelsConfig;
  allowedDeliveryChannels?: Partial<DeliveryChannelsConfig>;
  // Edge 10 Unified Inbox fields
  priority?: NotificationPriority;
  needsAction?: boolean;
  resourceEntityName?: string;
  sourceApplicationId?: string;
  allowFallbackEmail?: boolean;
}

export interface ReferralsNotificationSendResult {
  success: boolean;
  inAppNotificationId?: string;
  emailSent?: boolean;
  smsSent?: boolean;
  errors?: string[];
}

export interface NotificationBatchResult {
  SentCount: number;
  RecipientCount: number;
  FailedCount: number;
}

export interface StampActionCompletedParams {
  resourceRecordId: string;
  notificationTypeId?: string;
  notificationTypeName?: string;
  userId?: string;
}

export type SystemUserResolver = () => UserInfo | undefined;

/**
 * Abstract transport base registered via `@RegisterClass(BaseReferralsNotificationTransport, 'NotificationEngine')`
 * in `@mj-biz-apps/referrals-entities-server` so server runtimes invoke `NotificationEngine.Instance.SendNotification`
 * statically while `@mj-biz-apps/referrals-core` remains browser-bundle safe.
 */
export abstract class BaseReferralsNotificationTransport {
  public abstract SendNotification(
    params: SendReferralsNotificationParams,
    contextUser: UserInfo,
  ): Promise<ReferralsNotificationSendResult>;
}

const COORDINATOR_ROLE_SET = new Set(
  REFERRALS_NOTIFICATION_COORDINATOR_ROLES.map((r) => r.toLowerCase()),
);

interface DynamicNotificationEngineModule {
  NotificationEngine?: {
    Instance?: {
      Config(forceRefresh: boolean, contextUser?: UserInfo): Promise<void>;
      SendNotification(
        params: SendReferralsNotificationParams,
        contextUser: UserInfo,
      ): Promise<ReferralsNotificationSendResult>;
    };
  };
}

interface AsyncLocalStorageLike<T> {
  getStore(): T | undefined;
  run<R>(store: T, callback: () => R): R;
}

interface DynamicAsyncHooksModule {
  AsyncLocalStorage?: new <T>() => AsyncLocalStorageLike<T>;
}

function truncateText(text: string | null | undefined, maxLen: number): string {
  const cleaned = (text ?? '').trim();
  if (cleaned.length <= maxLen) return cleaned;
  return `${cleaned.slice(0, Math.max(0, maxLen - 1)).trimEnd()}…`;
}

function isNodeRuntime(): boolean {
  const proc = (globalThis as { process?: { versions?: { node?: NotificationJsonValue } } }).process;
  return typeof proc?.versions?.node === 'string';
}

function resolveProvider(
  provider?: IMetadataProvider & IRunViewProvider,
): (IMetadataProvider & IRunViewProvider) | undefined {
  const candidate = provider ?? (Metadata.Provider as (IMetadataProvider & IRunViewProvider) | undefined);
  if (candidate && 'RunView' in candidate && 'GetEntityObject' in candidate) {
    return candidate;
  }
  return undefined;
}

function createRunView(dp: IMetadataProvider & IRunViewProvider): RunView {
  if (typeof RunView.FromMetadataProvider === 'function') {
    return RunView.FromMetadataProvider(dp);
  }
  return new RunView(dp);
}

export class ReferralsNotificationService {
  private static _overrideTransport: BaseReferralsNotificationTransport | null = null;
  private static _systemUserResolver: SystemUserResolver | null = null;
  private static _asyncStorage: AsyncLocalStorageLike<ReadonlySet<string>> | null = null;
  private static _asyncStoragePromise: Promise<AsyncLocalStorageLike<ReadonlySet<string>> | null> | null = null;
  private static readonly _fallbackManagedScopes = new Map<string, number>();

  /**
   * Test hook to inject a mock transport without touching global registries.
   * Pass `null` to restore normal `ClassFactory` / `NotificationEngine` resolution.
   */
  public static SetTransportForTesting(transport: BaseReferralsNotificationTransport | null): void {
    ReferralsNotificationService._overrideTransport = transport;
  }

  /**
   * Configures a server-side system user resolver (registered by `@mj-biz-apps/referrals-server`
   * using `UserCache.Instance.GetSystemUser()`) so cross-user recipient lookups, notification
   * delivery, and multi-recipient `ActionCompletedAt` stamping run with server privileges
   * rather than the acting member/seeker's restricted RLS context.
   */
  public static SetSystemUserResolver(resolver: SystemUserResolver | null): void {
    ReferralsNotificationService._systemUserResolver = resolver;
  }

  /**
   * Resolves the privileged system user for cross-user notification reads/writes when available,
   * falling back to `fallbackUser` in non-server or unit-test environments.
   */
  public static ResolveDeliveryUser(fallbackUser: UserInfo): UserInfo {
    try {
      const resolved = ReferralsNotificationService._systemUserResolver?.();
      if (resolved) {
        return resolved;
      }
    } catch {
      // Fall back to caller user if resolver is not yet initialized
    }
    return fallbackUser;
  }

  private static ensureAsyncStorage(): Promise<AsyncLocalStorageLike<ReadonlySet<string>> | null> {
    if (!ReferralsNotificationService._asyncStoragePromise) {
      ReferralsNotificationService._asyncStoragePromise = (async () => {
        if (!isNodeRuntime()) {
          return null;
        }
        try {
          const asyncHooksPkg = ['node', 'async_hooks'].join(':');
          const mod = (await import(asyncHooksPkg)) as DynamicAsyncHooksModule;
          if (mod.AsyncLocalStorage) {
            ReferralsNotificationService._asyncStorage = new mod.AsyncLocalStorage<ReadonlySet<string>>();
          }
        } catch {
          ReferralsNotificationService._asyncStorage = null;
        }
        return ReferralsNotificationService._asyncStorage;
      })();
    }
    return ReferralsNotificationService._asyncStoragePromise;
  }

  /**
   * Marks a `(scopeKind, recordId)` key as managed by a higher-level domain service
   * (such as `CascadeRoutingService`) for the current async execution context so server
   * entity save hooks do not emit duplicate notifications during the same operation while
   * unrelated concurrent requests remain isolated.
   */
  public static async WithManagedScope<T>(
    scopeKind: 'assignment' | 'outcome' | 'feedback' | 'escalation',
    recordId: string,
    fn: () => Promise<T>,
  ): Promise<T> {
    const key = `${scopeKind}:${recordId.trim().toLowerCase()}`;
    const storage = await ReferralsNotificationService.ensureAsyncStorage();
    if (storage) {
      const parent = storage.getStore();
      const next = new Set<string>(parent ?? []);
      next.add(key);
      return await storage.run(next, fn);
    }

    const prev = ReferralsNotificationService._fallbackManagedScopes.get(key) ?? 0;
    ReferralsNotificationService._fallbackManagedScopes.set(key, prev + 1);
    try {
      return await fn();
    } finally {
      const remaining = (ReferralsNotificationService._fallbackManagedScopes.get(key) ?? 1) - 1;
      if (remaining <= 0) {
        ReferralsNotificationService._fallbackManagedScopes.delete(key);
      } else {
        ReferralsNotificationService._fallbackManagedScopes.set(key, remaining);
      }
    }
  }

  public static IsManagedByService(
    scopeKind: 'assignment' | 'outcome' | 'feedback' | 'escalation',
    recordId: string | null | undefined,
  ): boolean {
    if (!recordId) return false;
    const key = `${scopeKind}:${recordId.trim().toLowerCase()}`;
    const store = ReferralsNotificationService._asyncStorage?.getStore();
    if (store?.has(key)) {
      return true;
    }
    return (ReferralsNotificationService._fallbackManagedScopes.get(key) ?? 0) > 0;
  }

  private static resolveRegisteredTransport(): BaseReferralsNotificationTransport | null {
    if (ReferralsNotificationService._overrideTransport) {
      return ReferralsNotificationService._overrideTransport;
    }
    try {
      const registered = MJGlobal.Instance.ClassFactory.CreateInstance<BaseReferralsNotificationTransport>(
        BaseReferralsNotificationTransport,
        'NotificationEngine',
      );
      if (registered) {
        return registered;
      }
    } catch {
      // Fall through to dynamic NotificationEngine loader
    }
    return null;
  }

  /**
   * Sends a single notification through `NotificationEngine` (never directly writing
   * `MJ: User Notifications`). Fails soft and returns `{ success: false }` on error.
   */
  public static async SendNotification(
    params: SendReferralsNotificationParams,
    contextUser: UserInfo,
  ): Promise<ReferralsNotificationSendResult> {
    try {
      const validUserId = AssertValidUUID(params.userId, 'userId');
      const deliveryUser = ReferralsNotificationService.ResolveDeliveryUser(contextUser);
      const normalizedParams: SendReferralsNotificationParams = {
        ...params,
        userId: validUserId,
        sourceApplicationId: params.sourceApplicationId ?? REFERRALS_APPLICATION_ID,
      };

      const registered = ReferralsNotificationService.resolveRegisteredTransport();
      if (registered) {
        return await registered.SendNotification(normalizedParams, deliveryUser);
      }

      if (!isNodeRuntime()) {
        return {
          success: false,
          errors: ['NotificationEngine is only available in server runtimes.'],
        };
      }

      // Computed package specifier prevents browser bundlers (esbuild) from pulling
      // server-only @memberjunction/notifications dependencies into Angular elements.
      const notificationsPkg = ['@memberjunction', 'notifications'].join('/');
      const mod = (await import(notificationsPkg)) as DynamicNotificationEngineModule;
      const engine = mod.NotificationEngine?.Instance;
      if (!engine) {
        return {
          success: false,
          errors: ['NotificationEngine.Instance is unavailable.'],
        };
      }
      await engine.Config(false, deliveryUser);
      return await engine.SendNotification(normalizedParams, deliveryUser);
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      LogError(`[ReferralsNotificationService] Failed sending '${params.typeNameOrId}': ${message}`);
      return { success: false, errors: [message] };
    }
  }

  /**
   * Resolves the linked MJ `UserID` for a `ProfessionalProfile`, falling back to
   * `MJ_BizApps_Common: People.LinkedUserID` when `ProfessionalProfile.UserID` is null.
   */
  public static async ResolveProfessionalUserId(
    professionalProfileId: string | null | undefined,
    contextUser: UserInfo,
    provider?: IMetadataProvider & IRunViewProvider,
  ): Promise<string | null> {
    if (!professionalProfileId) return null;
    const dp = resolveProvider(provider);
    if (!dp) return null;
    const deliveryUser = ReferralsNotificationService.ResolveDeliveryUser(contextUser);
    try {
      const validProfileId = AssertValidUUID(professionalProfileId, 'ProfessionalProfileID');
      const profile = await dp.GetEntityObject<ProfessionalProfileEntity>(
        'MJ_BizApps_Referrals: Professional Profiles',
        deliveryUser,
      );
      if (!(await profile.Load(validProfileId))) {
        return null;
      }
      if (profile.UserID && profile.UserID.trim()) {
        return profile.UserID.trim();
      }
      if (profile.PersonID && profile.PersonID.trim()) {
        const validPersonId = AssertValidUUID(profile.PersonID, 'PersonID');
        const rv = createRunView(dp);
        const personRes = await rv.RunView<{ LinkedUserID?: string | null }>(
          {
            EntityName: 'MJ_BizApps_Common: People',
            ExtraFilter: `ID = '${EscapeSqlLiteral(validPersonId)}'`,
            Fields: ['LinkedUserID'],
            MaxRows: 1,
            ResultType: 'simple',
          },
          deliveryUser,
        );
        const linked = personRes.Success ? personRes.Results?.[0]?.LinkedUserID : null;
        if (linked && linked.trim()) {
          return linked.trim();
        }
      }
    } catch (err) {
      LogError(
        `[ReferralsNotificationService] Failed resolving UserID for ProfessionalProfile '${professionalProfileId}': ${err instanceof Error ? err.message : String(err)}`,
      );
    }
    return null;
  }

  /**
   * Resolves active Referral Coordinator and Association Administrator MJ `UserID`s via
   * `RunView` on `'MJ: User Roles'` and `'MJ: Users'`. Filters `IsActive` in TypeScript
   * for SQL Server / PostgreSQL dual-dialect compatibility, and fails closed if `'MJ: Users'`
   * cannot be verified.
   */
  public static async ResolveCoordinatorAndAdminUserIds(
    contextUser: UserInfo,
    provider?: IMetadataProvider & IRunViewProvider,
  ): Promise<string[]> {
    const dp = resolveProvider(provider);
    if (!dp) return [];
    const deliveryUser = ReferralsNotificationService.ResolveDeliveryUser(contextUser);
    try {
      const rv = createRunView(dp);
      const roleFilter = REFERRALS_NOTIFICATION_COORDINATOR_ROLES.map(
        (role) => `'${EscapeSqlLiteral(role)}'`,
      ).join(', ');
      const userRolesRes = await rv.RunView<{ UserID?: string | null; Role?: string | null }>(
        {
          EntityName: 'MJ: User Roles',
          ExtraFilter: `Role IN (${roleFilter})`,
          Fields: ['UserID', 'Role'],
          ResultType: 'simple',
        },
        deliveryUser,
      );
      if (!userRolesRes.Success || !userRolesRes.Results?.length) {
        return [];
      }

      const deduped = new Map<string, string>();
      for (const row of userRolesRes.Results) {
        const uid = typeof row.UserID === 'string' ? row.UserID.trim() : '';
        const role = typeof row.Role === 'string' ? row.Role.trim().toLowerCase() : '';
        if (!uid) continue;
        if (role && !COORDINATOR_ROLE_SET.has(role)) continue;
        try {
          const validId = AssertValidUUID(uid, 'UserID');
          deduped.set(validId.toLowerCase(), validId);
        } catch {
          // Skip malformed UserID entries
        }
      }

      if (deduped.size === 0) {
        return [];
      }

      // Query MJ: Users without SQL-dialect-specific BIT/BOOLEAN literals, then filter
      // active users in TypeScript (dual-dialect safe across SQL Server and PostgreSQL).
      const idsClause = Array.from(deduped.values())
        .map((id) => `'${EscapeSqlLiteral(id)}'`)
        .join(', ');
      const usersRes = await rv.RunView<{ ID?: string | null; IsActive?: boolean | number | null }>(
        {
          EntityName: 'MJ: Users',
          ExtraFilter: `ID IN (${idsClause})`,
          Fields: ['ID', 'IsActive'],
          ResultType: 'simple',
        },
        deliveryUser,
      );
      if (!usersRes.Success || !usersRes.Results) {
        return [];
      }

      const activeIds = new Map<string, string>();
      for (const u of usersRes.Results) {
        if (u.IsActive === false || u.IsActive === 0) continue;
        const uid = typeof u.ID === 'string' ? u.ID.trim() : '';
        if (!uid) continue;
        try {
          const validId = AssertValidUUID(uid, 'UserID');
          activeIds.set(validId.toLowerCase(), validId);
        } catch {
          // Skip invalid ID
        }
      }
      return Array.from(activeIds.values());
    } catch (err) {
      LogError(
        `[ReferralsNotificationService] Failed resolving coordinator/admin users: ${err instanceof Error ? err.message : String(err)}`,
      );
      return [];
    }
  }

  /**
   * Emits `Referrals: Assignment Offered` to the offered professional's linked MJ User.
   * Respects conflict-check privacy rules:
   * - Includes party names and client display name in `resourceConfiguration` for in-app
   *   conflict screening while redacting direct seeker contact PII (`SeekerEmail`, `SeekerPhone`).
   * - Excludes free-text `MatterSummary` from `message` (used for email fallback) so
   *   seeker-authored free text never leaks into pre-acceptance emails.
   */
  public static async NotifyAssignmentOffered(input: {
    assignment: ReferralAssignmentEntity;
    request: ReferralRequestEntity;
    contextUser: UserInfo;
    provider?: IMetadataProvider & IRunViewProvider;
  }): Promise<ReferralsNotificationSendResult> {
    const { assignment, request, contextUser, provider } = input;
    const dp = resolveProvider(provider);
    const deliveryUser = ReferralsNotificationService.ResolveDeliveryUser(contextUser);
    try {
      const recipientUserId = await ReferralsNotificationService.ResolveProfessionalUserId(
        assignment.ProfessionalProfileID,
        contextUser,
        dp,
      );
      if (!recipientUserId) {
        return {
          success: false,
          errors: [
            `No linked MJ UserID found for ProfessionalProfile '${assignment.ProfessionalProfileID}'.`,
          ],
        };
      }

      let practiceAreaName = request.PracticeArea ?? null;
      let jurisdictionName = request.Jurisdiction ?? null;
      if ((!practiceAreaName && request.PracticeAreaID) || (!jurisdictionName && request.JurisdictionID)) {
        try {
          if (dp) {
            await ReferralsEngineBase.Instance.Config(false, deliveryUser, dp);
          }
          const engine = ReferralsEngineBase.Instance;
          if (!practiceAreaName && request.PracticeAreaID) {
            practiceAreaName = engine.PracticeAreaById(request.PracticeAreaID)?.Name ?? null;
          }
          if (!jurisdictionName && request.JurisdictionID) {
            jurisdictionName = engine.JurisdictionById(request.JurisdictionID)?.Name ?? null;
          }
        } catch {
          // Lookups are optional enrichment
        }
      }

      const conflictParties: ReferralAssignmentConflictPartySummary[] = [];
      if (dp && request.ID) {
        try {
          const validRequestId = AssertValidUUID(request.ID, 'ReferralRequestID');
          const rv = createRunView(dp);
          const partiesRes = await rv.RunView<ConflictCheckPartyEntity>(
            {
              EntityName: 'MJ_BizApps_Referrals: Conflict Check Parties',
              ExtraFilter: `ReferralRequestID = '${EscapeSqlLiteral(validRequestId)}'`,
              ResultType: 'simple',
            },
            deliveryUser,
          );
          if (partiesRes.Success && partiesRes.Results) {
            for (const party of partiesRes.Results) {
              if (!party.PartyName) continue;
              conflictParties.push({
                partyName: party.PartyName,
                partyRole: party.PartyRole ?? 'Adverse',
                organizationName: party.OrganizationName ?? null,
              });
            }
          }
        } catch {
          // Proceed even if conflict party enrichment fails
        }
      }

      const expiresAtIso = assignment.SLADeadlineAt
        ? new Date(assignment.SLADeadlineAt).toISOString()
        : null;
      const inAppSummary = truncateText(
        request.MatterSummary || request.MatterTitle || `Referral ${request.RequestNumber}`,
        280,
      );

      // Privacy invariant:
      // 1. NEVER include SeekerEmail or SeekerPhone in pre-acceptance offer payload.
      // 2. NEVER default missing ConflictStatus to 'Cleared' (fail closed as 'Pending').
      // 3. Keep seeker-authored free text (MatterTitle, MatterSummary) inside resourceConfiguration
      //    for in-app display only; omit it from outbound email title/message.
      const cardPayload: ReferralAssignmentCardPayload = {
        cardDriver: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
        assignmentId: assignment.ID,
        referralId: request.ID,
        requestNumber: request.RequestNumber || null,
        matterTitle: request.MatterTitle ? truncateText(request.MatterTitle, 160) : null,
        referralSummary: inAppSummary,
        practiceArea: practiceAreaName,
        jurisdiction: jurisdictionName,
        urgencyLevel: request.UrgencyLevel ?? 'Standard',
        conflictStatus: assignment.ConflictStatus ?? 'Pending',
        conflictParties,
        clientInfo: {
          clientName: request.SeekerName || 'Prospective Client',
          companyName: request.SeekerCompany ?? null,
          requiresProBono: Boolean(request.RequiresProBono),
          contactRedactedUntilAccepted: true,
        },
        expiresAt: expiresAtIso,
        cascadeOrder: assignment.CascadeOrder ?? null,
        matchScore: assignment.MatchScore ?? null,
      };

      const titlePrefix = request.RequestNumber ? `[${request.RequestNumber}] ` : '';
      const titleSuffix = practiceAreaName ? ` — ${practiceAreaName}` : '';
      // Email-safe subject & body: excludes seeker-authored MatterTitle and MatterSummary
      // so confidential free text never leaks into pre-acceptance emails.
      const title = `${titlePrefix}New Referral Assignment Offer${titleSuffix}`;
      const locationParts = [practiceAreaName, jurisdictionName].filter(Boolean).join(' • ');
      const message = [
        locationParts ? `New referral offer (${locationParts}).` : 'You have a new referral assignment offer.',
        expiresAtIso
          ? `Open the Unified Inbox to review conflict-check parties and respond by ${expiresAtIso}.`
          : 'Open the Unified Inbox to review conflict-check parties and accept or decline.',
      ].join(' ');

      const sendResult = await ReferralsNotificationService.SendNotification(
        {
          userId: recipientUserId,
          typeNameOrId: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
          title,
          message,
          priority: 'High',
          needsAction: true,
          resourceEntityName: 'MJ_BizApps_Referrals: Referral Assignments',
          resourceRecordId: assignment.ID,
          resourceConfiguration: cardPayload as object as NotificationPayloadMap,
          sourceApplicationId: REFERRALS_APPLICATION_ID,
          allowFallbackEmail: true,
        },
        contextUser,
      );
      if (!sendResult.success) {
        ReferralTelemetry.RecordOperation({
          Operation: 'AssignmentOfferNotifyFailed',
          ElapsedMs: 0,
          UserID: contextUser?.ID,
          Metrics: {
            assignmentId: assignment.ID,
            message: sendResult.errors?.join('; ') ?? 'Unknown notification error',
          },
        });
      }
      return sendResult;
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      LogError(`[ReferralsNotificationService] NotifyAssignmentOffered failed: ${message}`);
      return { success: false, errors: [message] };
    }
  }

  /**
   * Emits `Referrals: SLA Escalation` to all active Referral Coordinators and Association Admins.
   */
  public static async NotifySlaEscalation(input: {
    escalation: ReferralEscalationEntity;
    request: ReferralRequestEntity;
    contextUser: UserInfo;
    provider?: IMetadataProvider & IRunViewProvider;
  }): Promise<NotificationBatchResult> {
    const { escalation, request, contextUser, provider } = input;
    const recipientIds = await ReferralsNotificationService.ResolveCoordinatorAndAdminUserIds(
      contextUser,
      provider,
    );
    if (recipientIds.length === 0) {
      return { SentCount: 0, RecipientCount: 0, FailedCount: 0 };
    }

    const requestLabel = request.RequestNumber || request.ID;
    const title = `SLA Escalation (L${escalation.EscalationLevel}): ${requestLabel} — ${escalation.TriggerType}`;
    // Use structured non-PII escalation text for email safety (free-text escalation Notes
    // remain visible inside the Escalation Console).
    const message = `Escalation Level ${escalation.EscalationLevel} (${escalation.TriggerType}) raised for referral ${requestLabel}. Recommended action: ${escalation.RecommendedAction ?? 'Review'}. Open the Escalation Console to review and respond.`;

    const resourceConfig: NotificationPayloadMap = {
      escalationId: escalation.ID,
      referralId: request.ID,
      requestNumber: request.RequestNumber || null,
      referralAssignmentId: escalation.ReferralAssignmentID ?? null,
      triggerType: escalation.TriggerType,
      escalationLevel: escalation.EscalationLevel,
      recommendedAction: escalation.RecommendedAction ?? null,
    };

    let sentCount = 0;
    let failedCount = 0;
    for (const userId of recipientIds) {
      const res = await ReferralsNotificationService.SendNotification(
        {
          userId,
          typeNameOrId: REFERRALS_NOTIFICATION_TYPES.SLA_ESCALATION,
          title,
          message,
          priority: 'High',
          needsAction: true,
          resourceEntityName: 'MJ_BizApps_Referrals: Referral Escalations',
          resourceRecordId: escalation.ID,
          resourceConfiguration: resourceConfig,
          sourceApplicationId: REFERRALS_APPLICATION_ID,
          allowFallbackEmail: true,
        },
        contextUser,
      );
      if (res.success) {
        sentCount++;
      } else {
        failedCount++;
      }
    }

    return {
      SentCount: sentCount,
      RecipientCount: recipientIds.length,
      FailedCount: failedCount,
    };
  }

  /**
   * Emits `Referrals: Outcome & Feedback Recorded` to the referring professional (if present)
   * and Referral Coordinators/Association Admins, always excluding the acting user (`contextUser.ID`).
   */
  public static async NotifyOutcomeOrFeedbackRecorded(input: {
    kind: 'Outcome' | 'Feedback';
    recordId: string;
    request: ReferralRequestEntity;
    assignmentId?: string | null;
    outcomeStatus: string;
    rating?: number | null;
    submittedByType?: string | null;
    contextUser: UserInfo;
    provider?: IMetadataProvider & IRunViewProvider;
  }): Promise<NotificationBatchResult> {
    const {
      kind,
      recordId,
      request,
      assignmentId,
      outcomeStatus,
      rating,
      submittedByType,
      contextUser,
      provider,
    } = input;

    const dp = resolveProvider(provider);
    const recipients = new Map<string, string>();

    try {
      const referringProUserId = request.ReferringProfessionalID
        ? await ReferralsNotificationService.ResolveProfessionalUserId(
            request.ReferringProfessionalID,
            contextUser,
            dp,
          )
        : null;
      const coordinatorIds = await ReferralsNotificationService.ResolveCoordinatorAndAdminUserIds(
        contextUser,
        dp,
      );

      if (referringProUserId) {
        recipients.set(referringProUserId.toLowerCase(), referringProUserId);
      }
      for (const coordId of coordinatorIds) {
        recipients.set(coordId.toLowerCase(), coordId);
      }

      // Exclude the acting user so actors do not receive self-notifications.
      if (contextUser?.ID) {
        for (const [key, uid] of recipients.entries()) {
          if (UUIDsEqual(uid, contextUser.ID)) {
            recipients.delete(key);
          }
        }
      }

      if (recipients.size === 0) {
        return { SentCount: 0, RecipientCount: 0, FailedCount: 0 };
      }

      const requestLabel = request.RequestNumber || request.ID;
      const entityName =
        kind === 'Outcome'
          ? 'MJ_BizApps_Referrals: Referral Outcomes'
          : 'MJ_BizApps_Referrals: Referral Feedbacks';
      const title =
        kind === 'Outcome'
          ? `Referral Outcome Recorded: ${requestLabel} (${outcomeStatus})`
          : `Referral Feedback Recorded: ${requestLabel}${rating != null ? ` (${rating}/5)` : ''}`;
      const message =
        kind === 'Outcome'
          ? `Referral ${requestLabel} outcome was recorded as '${outcomeStatus}'.`
          : `${submittedByType ?? 'Participant'} submitted feedback (${rating ?? 'N/A'}/5, outcome: ${outcomeStatus}) for referral ${requestLabel}.`;

      const resourceConfig: NotificationPayloadMap = {
        kind,
        recordId,
        referralId: request.ID,
        requestNumber: request.RequestNumber || null,
        referralAssignmentId: assignmentId ?? null,
        outcomeStatus,
        rating: rating ?? null,
        submittedByType: submittedByType ?? null,
      };

      let sentCount = 0;
      let failedCount = 0;
      for (const userId of recipients.values()) {
        const res = await ReferralsNotificationService.SendNotification(
          {
            userId,
            typeNameOrId: REFERRALS_NOTIFICATION_TYPES.OUTCOME_FEEDBACK_RECORDED,
            title,
            message,
            priority: 'Low',
            needsAction: false,
            resourceEntityName: entityName,
            resourceRecordId: recordId,
            resourceConfiguration: resourceConfig,
            sourceApplicationId: REFERRALS_APPLICATION_ID,
            allowFallbackEmail: false,
          },
          contextUser,
        );
        if (res.success) {
          sentCount++;
        } else {
          failedCount++;
        }
      }

      return {
        SentCount: sentCount,
        RecipientCount: recipients.size,
        FailedCount: failedCount,
      };
    } catch (err) {
      LogError(
        `[ReferralsNotificationService] NotifyOutcomeOrFeedbackRecorded failed: ${err instanceof Error ? err.message : String(err)}`,
      );
      return { SentCount: 0, RecipientCount: recipients.size, FailedCount: recipients.size };
    }
  }

  /**
   * Auto-completion sync: stamps `ActionCompletedAt` on ALL open `'MJ: User Notifications'`
   * rows matching `ResourceRecordID` (and optional `NotificationTypeID` / `UserID`).
   *
   * - Runs under the resolved server system user so multi-recipient notifications (e.g.
   *   SLA Escalations sent to multiple coordinators) are stamped across all recipients.
   * - Uses `RunView` with `ResultType: 'entity_object'` and stamps the `ActionCompletedAt` field.
   * - Never instantiates or inserts new user notification entity rows directly.
   * - Fails gracefully (including pre-Edge-10 schemas lacking `ActionCompletedAt`) and never breaks
   *   the primary domain transaction.
   */
  public static async StampNotificationsActionCompleted(
    params: StampActionCompletedParams,
    contextUser: UserInfo,
    provider?: IMetadataProvider & IRunViewProvider,
  ): Promise<number> {
    const dp = resolveProvider(provider);
    if (!dp || !params.resourceRecordId) {
      return 0;
    }

    const deliveryUser = ReferralsNotificationService.ResolveDeliveryUser(contextUser);

    try {
      const validRecordId = AssertValidUUID(params.resourceRecordId, 'resourceRecordId');
      const filters: string[] = [
        `ResourceRecordID = '${EscapeSqlLiteral(validRecordId)}'`,
        'ActionCompletedAt IS NULL',
      ];

      if (params.notificationTypeId) {
        const validTypeId = AssertValidUUID(params.notificationTypeId, 'notificationTypeId');
        filters.push(`NotificationTypeID = '${EscapeSqlLiteral(validTypeId)}'`);
      }

      if (params.userId) {
        const validUserId = AssertValidUUID(params.userId, 'userId');
        filters.push(`UserID = '${EscapeSqlLiteral(validUserId)}'`);
      }

      const rv = createRunView(dp);
      const res = await rv.RunView<BaseEntity>(
        {
          EntityName: 'MJ: User Notifications',
          ExtraFilter: filters.join(' AND '),
          ResultType: 'entity_object',
        },
        deliveryUser,
      );

      if (!res.Success || !res.Results || res.Results.length === 0) {
        return 0;
      }

      const now = new Date();
      let stampedCount = 0;

      for (const row of res.Results) {
        if (params.notificationTypeName && !params.notificationTypeId) {
          const rowTypeName = typeof row.Get === 'function' ? row.Get(NOTIFICATION_TYPE_FIELD) : undefined;
          if (
            typeof rowTypeName === 'string' &&
            rowTypeName.trim().length > 0 &&
            rowTypeName.trim().toLowerCase() !== params.notificationTypeName.trim().toLowerCase()
          ) {
            continue;
          }
        }

        try {
          if (typeof row.Set === 'function') {
            row.Set(ACTION_COMPLETED_AT_FIELD, now);
          } else {
            (row as object as NotificationPayloadMap)[ACTION_COMPLETED_AT_FIELD] = now;
          }
          const saved = await row.Save();
          if (saved) {
            stampedCount++;
          }
        } catch (saveErr) {
          LogError(
            `[ReferralsNotificationService] Failed stamping ActionCompletedAt on notification row: ${saveErr instanceof Error ? saveErr.message : String(saveErr)}`,
          );
        }
      }

      return stampedCount;
    } catch (err) {
      ReferralTelemetry.RecordOperation({
        Operation: 'StampNotificationsActionCompletedFailed',
        ElapsedMs: 0,
        UserID: contextUser?.ID,
        Metrics: {
          resourceRecordId: params.resourceRecordId,
          message: err instanceof Error ? err.message : String(err),
        },
      });
      return 0;
    }
  }
}
