import { AssertValidUUID, InvalidUUIDError } from '../validation.js';
import type {
  BaseNotificationCardDriverLike,
  NotificationActionResult,
  NotificationCardAction,
  NotificationCardBadge,
  NotificationCardContext,
  NotificationCardModel,
  NotificationCardRegistryLike,
  NotificationFeedRecord,
  NotificationJsonValue,
  NotificationNavigationIntent,
  NotificationPayloadMap,
  NotificationResolvedBanner,
  ReferralAssignmentCardPayload,
  ReferralAssignmentClientInfo,
  ReferralAssignmentConflictPartySummary,
} from './notification-card-types.js';

export const REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY = 'ReferralAssignmentCard';
export const REFERRALS_ASSIGNMENT_OFFERED_TYPE_NAME = 'Referrals: Assignment Offered';

const CONFLICT_ATTESTATION_PROMPT =
  'I confirm I have reviewed the client and conflict-check parties and have no conflict of interest.';

function asNonEmptyString(value: NotificationJsonValue): string | null {
  return typeof value === 'string' && value.trim().length > 0 ? value.trim() : null;
}

function asFiniteNumber(value: NotificationJsonValue): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

function sanitizeClientInfo(raw: NotificationJsonValue): ReferralAssignmentClientInfo | null {
  if (!raw || typeof raw !== 'object') {
    return null;
  }
  const obj = raw as NotificationPayloadMap;
  const clientName = asNonEmptyString(obj['clientName']);
  if (!clientName) {
    return null;
  }
  return {
    clientName,
    companyName: asNonEmptyString(obj['companyName']),
    requiresProBono: typeof obj['requiresProBono'] === 'boolean' ? obj['requiresProBono'] : undefined,
    contactRedactedUntilAccepted: true,
  };
}

function sanitizeConflictParties(raw: NotificationJsonValue): ReferralAssignmentConflictPartySummary[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const parties: ReferralAssignmentConflictPartySummary[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const obj = item as NotificationPayloadMap;
    const partyName = asNonEmptyString(obj['partyName']);
    if (!partyName) continue;
    parties.push({
      partyName,
      partyRole: asNonEmptyString(obj['partyRole']) ?? 'Adverse',
      organizationName: asNonEmptyString(obj['organizationName']),
    });
  }
  return parties;
}

/**
 * Safely parses `ResourceConfiguration` (JSON string or plain object) into a sanitized
 * {@link ReferralAssignmentCardPayload}. Never throws on malformed input and
 * defensively strips any unexpected contact PII fields.
 */
export function ParseReferralAssignmentPayload(
  rawConfig: string | NotificationPayloadMap | null | undefined,
  fallbackAssignmentId?: string | null,
): ReferralAssignmentCardPayload | null {
  if (!rawConfig) {
    if (!fallbackAssignmentId) return null;
    return {
      cardDriver: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
      assignmentId: fallbackAssignmentId,
      referralId: '',
    };
  }
  try {
    let parsedValue: NotificationJsonValue = rawConfig;
    if (typeof parsedValue === 'string') {
      parsedValue = JSON.parse(parsedValue) as NotificationJsonValue;
      // Defensively unwrap if a legacy producer double-encoded JSON
      if (typeof parsedValue === 'string') {
        parsedValue = JSON.parse(parsedValue) as NotificationJsonValue;
      }
    }
    if (!parsedValue || typeof parsedValue !== 'object') {
      return null;
    }
    const parsed = parsedValue as NotificationPayloadMap;
    if (!parsed || typeof parsed !== 'object') {
      return null;
    }
    const assignmentId = asNonEmptyString(parsed['assignmentId']) ?? asNonEmptyString(fallbackAssignmentId) ?? '';
    const referralId = asNonEmptyString(parsed['referralId']) ?? '';
    if (!assignmentId && !referralId) {
      return null;
    }
    return {
      cardDriver: asNonEmptyString(parsed['cardDriver']) ?? undefined,
      assignmentId,
      referralId,
      requestNumber: asNonEmptyString(parsed['requestNumber']),
      matterTitle: asNonEmptyString(parsed['matterTitle']),
      referralSummary: asNonEmptyString(parsed['referralSummary']),
      practiceArea: asNonEmptyString(parsed['practiceArea']),
      jurisdiction: asNonEmptyString(parsed['jurisdiction']),
      urgencyLevel: asNonEmptyString(parsed['urgencyLevel']),
      conflictStatus: asNonEmptyString(parsed['conflictStatus']),
      conflictParties: sanitizeConflictParties(parsed['conflictParties']),
      clientInfo: sanitizeClientInfo(parsed['clientInfo']),
      expiresAt: asNonEmptyString(parsed['expiresAt']),
      cascadeOrder: asFiniteNumber(parsed['cascadeOrder']),
      matchScore: asFiniteNumber(parsed['matchScore']),
    };
  } catch {
    if (!fallbackAssignmentId) return null;
    return {
      cardDriver: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
      assignmentId: fallbackAssignmentId,
      referralId: '',
    };
  }
}

function formatSlaLabel(expiresAtIso: string | null | undefined, nowMs: number): { label: string; expired: boolean; urgent: boolean } | null {
  if (!expiresAtIso) return null;
  const deadlineMs = new Date(expiresAtIso).getTime();
  if (!Number.isFinite(deadlineMs)) return null;
  const diffMs = deadlineMs - nowMs;
  if (diffMs <= 0) {
    return { label: 'SLA Expired', expired: true, urgent: true };
  }
  const totalMinutes = Math.floor(diffMs / 60_000);
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  const label = hours > 0 ? `${hours}h ${minutes}m remaining` : `${minutes}m remaining`;
  return { label, expired: false, urgent: diffMs <= 2 * 60 * 60 * 1000 };
}

function buildNavigationIntent(
  notification: NotificationFeedRecord,
  payload: ReferralAssignmentCardPayload | null,
): NotificationNavigationIntent | null {
  const assignmentId = payload?.assignmentId || asNonEmptyString(notification.ResourceRecordID);
  if (assignmentId) {
    return {
      Kind: 'entity-record',
      EntityName: 'MJ_BizApps_Referrals: Referral Assignments',
      RecordID: assignmentId,
      AppName: 'Referrals',
    };
  }
  if (payload?.referralId) {
    return {
      Kind: 'entity-record',
      EntityName: 'MJ_BizApps_Referrals: Referral Requests',
      RecordID: payload.referralId,
      AppName: 'Referrals',
    };
  }
  return {
    Kind: 'app-route',
    AppName: 'Referrals',
    NavItemName: 'Pro Lead Inbox',
  };
}

/**
 * Pure L0 Notification Card Driver for `Referrals: Assignment Offered`.
 *
 * Implements the Edge 10 `@memberjunction/notifications-core` `BaseNotificationCardDriver`
 * contract with inline Accept (requiring conflict-check attestation) and Decline actions.
 */
export class ReferralAssignmentCardDriver implements BaseNotificationCardDriverLike {
  public readonly DriverKey = REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY;

  public CanRender(notification: NotificationFeedRecord): boolean {
    if (!notification) return false;
    if (notification.CardDriverClass === this.DriverKey) {
      return true;
    }
    if (notification.NotificationType === REFERRALS_ASSIGNMENT_OFFERED_TYPE_NAME) {
      return true;
    }
    if (notification.ResourceConfiguration) {
      const payload = ParseReferralAssignmentPayload(notification.ResourceConfiguration, notification.ResourceRecordID);
      if (payload?.cardDriver === this.DriverKey) {
        return true;
      }
    }
    return false;
  }

  public BuildCardModel(
    notification: NotificationFeedRecord,
    context?: NotificationCardContext,
  ): NotificationCardModel {
    const nowMs = (context?.Now ?? new Date()).getTime();
    const payload = ParseReferralAssignmentPayload(notification.ResourceConfiguration, notification.ResourceRecordID);
    const sla = formatSlaLabel(payload?.expiresAt, nowMs);
    const hasCompletedAt = Boolean(notification.ActionCompletedAt);
    const isExpired = Boolean(sla?.expired);
    const isResolved = hasCompletedAt || isExpired;

    const badges: NotificationCardBadge[] = [];
    if (payload?.practiceArea) {
      badges.push({ Label: payload.practiceArea, Tone: 'info', Icon: 'fa-solid fa-briefcase' });
    }
    if (payload?.jurisdiction) {
      badges.push({ Label: payload.jurisdiction, Tone: 'neutral', Icon: 'fa-solid fa-location-dot' });
    }
    if (payload?.urgencyLevel === 'Urgent' || payload?.urgencyLevel === 'High') {
      badges.push({
        Label: `${payload.urgencyLevel} Urgency`,
        Tone: payload.urgencyLevel === 'Urgent' ? 'danger' : 'warning',
        Icon: 'fa-solid fa-bolt',
      });
    }
    if (payload?.conflictStatus) {
      badges.push({
        Label: payload.conflictStatus === 'Cleared' ? 'Auto-Screen Cleared' : `Conflict: ${payload.conflictStatus}`,
        Tone: payload.conflictStatus === 'Cleared' ? 'success' : 'warning',
        Icon: 'fa-solid fa-shield-halved',
      });
    }
    if (sla) {
      badges.push({
        Label: sla.label,
        Tone: sla.expired ? 'danger' : sla.urgent ? 'warning' : 'info',
        Icon: 'fa-solid fa-clock',
      });
    }
    if (payload?.clientInfo?.requiresProBono) {
      badges.push({ Label: 'Pro Bono', Tone: 'info', Icon: 'fa-solid fa-handshake' });
    }

    const metadataRows: Array<{ Label: string; Value: string }> = [];
    if (payload?.requestNumber) {
      metadataRows.push({ Label: 'Request', Value: payload.requestNumber });
    }
    if (payload?.clientInfo?.clientName) {
      const clientDisplay = payload.clientInfo.companyName
        ? `${payload.clientInfo.clientName} (${payload.clientInfo.companyName})`
        : payload.clientInfo.clientName;
      metadataRows.push({ Label: 'Client (Conflict Check)', Value: clientDisplay });
    }
    if (payload?.conflictParties && payload.conflictParties.length > 0) {
      const preview = payload.conflictParties
        .slice(0, 4)
        .map((p) => (p.organizationName ? `${p.partyName} (${p.partyRole}, ${p.organizationName})` : `${p.partyName} (${p.partyRole})`))
        .join(', ');
      const suffix = payload.conflictParties.length > 4 ? ` +${payload.conflictParties.length - 4} more` : '';
      metadataRows.push({ Label: 'Conflict Parties', Value: `${preview}${suffix}` });
    }
    if (payload?.matchScore != null) {
      metadataRows.push({ Label: 'Match Score', Value: `${Math.round(payload.matchScore)}%` });
    }
    if (payload?.expiresAt) {
      metadataRows.push({ Label: 'SLA Deadline', Value: payload.expiresAt });
    }

    const actions: NotificationCardAction[] = [];
    if (!isResolved) {
      actions.push(
        {
          Key: 'accept',
          Label: 'Accept',
          Icon: 'fa-solid fa-check',
          Style: 'primary',
          RequiresConfirmation: true,
          ConfirmationPrompt: CONFLICT_ATTESTATION_PROMPT,
        },
        {
          Key: 'decline',
          Label: 'Decline',
          Icon: 'fa-solid fa-xmark',
          Style: 'danger',
        },
      );
    }
    actions.push({
      Key: 'open-target',
      Label: 'Open Assignment',
      Icon: 'fa-solid fa-arrow-up-right-from-square',
      Style: 'ghost',
    });

    let resolvedBanner: NotificationResolvedBanner | null = null;
    if (hasCompletedAt) {
      resolvedBanner = {
        Label: 'Assignment offer resolved',
        Tone: 'success',
        CompletedAt: notification.ActionCompletedAt ?? null,
      };
    } else if (isExpired) {
      resolvedBanner = {
        Label: 'Assignment offer expired',
        Tone: 'warning',
        Detail: 'The SLA response window for this offer has passed.',
      };
    }

    const createdAtIso = notification.__mj_CreatedAt
      ? new Date(notification.__mj_CreatedAt).toISOString()
      : null;

    return {
      NotificationID: notification.ID,
      DriverKey: this.DriverKey,
      Title: payload?.matterTitle || notification.Title?.trim() || 'New Referral Assignment Offered',
      Subtitle: payload?.requestNumber ? `Referral ${payload.requestNumber}` : null,
      Body:
        payload?.referralSummary ||
        notification.Message?.trim() ||
        'Review conflict check parties and accept or decline this referral assignment before the SLA deadline.',
      Icon: 'fa-user-tie',
      Color: '#0076B6',
      Priority: notification.Priority ?? 'High',
      NeedsAction: notification.NeedsAction ?? true,
      IsResolved: isResolved,
      Unread: notification.Unread,
      CreatedAt: createdAtIso,
      ExpiresAt: payload?.expiresAt ?? null,
      Badges: badges,
      MetadataRows: metadataRows,
      Actions: actions,
      ResolvedBanner: resolvedBanner,
      NavigationIntent: buildNavigationIntent(notification, payload),
      Payload: payload,
    };
  }

  public ResolveAction(
    actionKey: string,
    notification: NotificationFeedRecord,
    payload?: NotificationPayloadMap,
  ): NotificationActionResult {
    const normalizedKey = (actionKey ?? '').trim().toLowerCase();
    const parsedConfig = ParseReferralAssignmentPayload(notification.ResourceConfiguration, notification.ResourceRecordID);
    const navIntent = buildNavigationIntent(notification, parsedConfig);

    if (normalizedKey === 'open-target') {
      return {
        Handled: true,
        ActionKey: 'open-target',
        NavigationIntent: navIntent,
      };
    }

    if (normalizedKey === 'mark-done') {
      return {
        Handled: true,
        ActionKey: 'mark-done',
        MarkDone: true,
      };
    }

    if (normalizedKey === 'mark-read') {
      return {
        Handled: true,
        ActionKey: 'mark-read',
        MarkRead: true,
      };
    }

    if (normalizedKey === 'accept' || normalizedKey === 'decline') {
      if (notification.ActionCompletedAt) {
        return {
          Handled: false,
          ActionKey: normalizedKey,
          ValidationError: 'This referral assignment offer has already been resolved.',
        };
      }

      const rawAssignmentId =
        asNonEmptyString(payload?.['assignmentId']) ??
        parsedConfig?.assignmentId ??
        asNonEmptyString(notification.ResourceRecordID);
      if (!rawAssignmentId) {
        return {
          Handled: false,
          ActionKey: normalizedKey,
          ValidationError: 'ReferralAssignmentID is missing from the notification payload.',
        };
      }

      let validAssignmentId: string;
      try {
        validAssignmentId = AssertValidUUID(rawAssignmentId, 'ReferralAssignmentID');
      } catch (err) {
        return {
          Handled: false,
          ActionKey: normalizedKey,
          ValidationError: err instanceof InvalidUUIDError ? err.message : 'Invalid ReferralAssignmentID.',
        };
      }

      if (normalizedKey === 'accept') {
        if (parsedConfig?.expiresAt) {
          const deadlineMs = new Date(parsedConfig.expiresAt).getTime();
          if (Number.isFinite(deadlineMs) && deadlineMs <= Date.now()) {
            return {
              Handled: false,
              ActionKey: 'accept',
              ValidationError: 'This referral assignment offer SLA deadline has expired.',
            };
          }
        }

        const attested =
          payload?.['conflictCheckAttested'] === true || payload?.['conflictConfirmed'] === true;
        if (!attested) {
          return {
            Handled: false,
            ActionKey: 'accept',
            RequiresInput: true,
            ValidationError: 'Conflict-check attestation is required before accepting a referral assignment.',
          };
        }

        const notes =
          asNonEmptyString(payload?.['notes']) ??
          'Accepted via Unified Inbox after conflict-check attestation.';

        return {
          Handled: true,
          ActionKey: 'accept',
          OperationKey: 'Referrals.RespondToReferral',
          OperationInput: {
            ReferralAssignmentID: validAssignmentId,
            Action: 'Accept',
            Notes: notes,
            ConflictCheckAttested: true,
          },
          MarkDone: true,
          MarkRead: true,
          Message: 'Referral assignment accepted.',
        };
      }

      // decline
      const isConflict = payload?.['isConflict'] === true || payload?.['action'] === 'ConflictReject';
      const declineReason =
        asNonEmptyString(payload?.['declineReason']) ??
        asNonEmptyString(payload?.['reason']) ??
        (isConflict ? 'Self-reported conflict of interest.' : 'Declined via Unified Inbox.');
      const notes = asNonEmptyString(payload?.['notes']) ?? declineReason;

      return {
        Handled: true,
        ActionKey: 'decline',
        OperationKey: 'Referrals.RespondToReferral',
        OperationInput: {
          ReferralAssignmentID: validAssignmentId,
          Action: isConflict ? 'ConflictReject' : 'Decline',
          DeclineReason: declineReason,
          Notes: notes,
        },
        MarkDone: true,
        MarkRead: true,
        Message: isConflict ? 'Conflict of interest reported.' : 'Referral assignment declined.',
      };
    }

    return {
      Handled: false,
      ActionKey: normalizedKey,
      ValidationError: `Unsupported ReferralAssignmentCard action '${actionKey}'.`,
    };
  }
}

/**
 * Registers `ReferralAssignmentCardDriver` into an Edge 10 `DefaultNotificationCardRegistry`
 * (or any structurally compatible registry).
 */
export function RegisterReferralAssignmentCardDriver(registry: NotificationCardRegistryLike): void {
  registry.Register(new ReferralAssignmentCardDriver());
}
