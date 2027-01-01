/**
 * Edge 10 `@memberjunction/notifications-core` compatible L0 card driver types.
 *
 * Defined standalone so `@mj-biz-apps/referrals-core` compiles cleanly against
 * published `6.3.0-edge.4`..`edge.8` packages while remaining 100% structurally
 * assignable to `@memberjunction/notifications-core` on Edge 10 (`6.3.0-edge.10+`).
 */

export type NotificationPriority = 'Low' | 'Normal' | 'High';

export type NotificationJsonValue = string | number | boolean | Date | null | undefined | object;
export type NotificationPayloadMap = Record<string, NotificationJsonValue>;

export interface NotificationFeedRecord {
  ID: string;
  UserID: string;
  Title: string | null;
  Message: string | null;
  ResourceTypeID?: string | null;
  ResourceRecordID?: string | null;
  ResourceConfiguration?: string | null;
  Unread: boolean;
  NotificationTypeID?: string | null;
  NotificationType?: string | null;
  CardDriverClass?: string | null;
  Priority?: NotificationPriority | null;
  NeedsAction?: boolean;
  ActionCompletedAt?: Date | string | null;
  SourceApplicationID?: string | null;
  ResourceEntityName?: string | null;
  __mj_CreatedAt?: Date | string | null;
  __mj_UpdatedAt?: Date | string | null;
}

export interface NotificationCardContext {
  CurrentUserID?: string;
  Now?: Date;
  AppName?: string;
  Metadata?: NotificationPayloadMap;
}

export interface NotificationCardBadge {
  Label: string;
  Tone?: 'info' | 'success' | 'warning' | 'danger' | 'neutral';
  Icon?: string;
}

export interface NotificationCardAction {
  Key: string;
  Label: string;
  Icon?: string;
  Style?: 'primary' | 'secondary' | 'danger' | 'ghost' | 'success' | 'warning';
  Disabled?: boolean;
  RequiresConfirmation?: boolean;
  ConfirmationPrompt?: string;
}

export interface NotificationResolvedBanner {
  Label: string;
  Tone?: 'success' | 'info' | 'warning' | 'neutral';
  CompletedAt?: Date | string | null;
  ActorName?: string | null;
  Detail?: string | null;
}

export interface NotificationNavigationIntent {
  Kind: 'entity-record' | 'app-route' | 'url';
  EntityName?: string;
  RecordID?: string;
  AppName?: string;
  NavItemName?: string;
  Url?: string;
  QueryParams?: Record<string, string>;
}

export interface ReferralAssignmentConflictPartySummary {
  partyName: string;
  partyRole: string;
  organizationName?: string | null;
}

/**
 * Privacy-safe client summary included on pre-acceptance offer notifications.
 * Direct seeker contact PII (email/phone) is intentionally excluded until
 * conflict screening and acceptance complete.
 */
export interface ReferralAssignmentClientInfo {
  clientName: string;
  companyName?: string | null;
  requiresProBono?: boolean;
  contactRedactedUntilAccepted: true;
}

export interface ReferralAssignmentCardPayload {
  cardDriver?: string;
  assignmentId: string;
  referralId: string;
  requestNumber?: string | null;
  matterTitle?: string | null;
  referralSummary?: string | null;
  practiceArea?: string | null;
  jurisdiction?: string | null;
  urgencyLevel?: string | null;
  conflictStatus?: string | null;
  conflictParties?: ReferralAssignmentConflictPartySummary[];
  clientInfo?: ReferralAssignmentClientInfo | null;
  expiresAt?: string | null;
  cascadeOrder?: number | null;
  matchScore?: number | null;
}

export interface NotificationCardModel {
  NotificationID: string;
  DriverKey: string;
  Title: string;
  Subtitle?: string | null;
  Body: string;
  Icon: string;
  Color: string;
  Priority: NotificationPriority;
  NeedsAction: boolean;
  IsResolved: boolean;
  Unread: boolean;
  CreatedAt?: string | null;
  ExpiresAt?: string | null;
  Badges: NotificationCardBadge[];
  MetadataRows: Array<{ Label: string; Value: string }>;
  Actions: NotificationCardAction[];
  ResolvedBanner?: NotificationResolvedBanner | null;
  NavigationIntent?: NotificationNavigationIntent | null;
  Payload?: ReferralAssignmentCardPayload | null;
}

export interface NotificationActionResult {
  Handled: boolean;
  ActionKey: string;
  OperationKey?: string;
  OperationInput?: NotificationPayloadMap;
  NavigationIntent?: NotificationNavigationIntent | null;
  MarkRead?: boolean;
  MarkDone?: boolean;
  RequiresInput?: boolean;
  ValidationError?: string | null;
  Message?: string;
}

export interface BaseNotificationCardDriverLike {
  readonly DriverKey: string;
  CanRender(notification: NotificationFeedRecord): boolean;
  BuildCardModel(
    notification: NotificationFeedRecord,
    context?: NotificationCardContext,
  ): NotificationCardModel;
  ResolveAction(
    actionKey: string,
    notification: NotificationFeedRecord,
    payload?: NotificationPayloadMap,
  ): NotificationActionResult;
}

export interface NotificationCardRegistryLike {
  Register(driver: BaseNotificationCardDriverLike): void;
}
