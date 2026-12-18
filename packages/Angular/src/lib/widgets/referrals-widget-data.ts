import type { RunViewParams } from '@memberjunction/core';
import {
  AssertValidUUID,
  CurrentUtcQuarter,
  UUIDsEqual,
  type ReciprocityPeriod,
} from '@mj-biz-apps/referrals-core';
import {
  ReferralsEngineBase,
  type JurisdictionEntity,
  type PracticeAreaEntity,
  type ProfessionalCredentialEntity,
  type ProfessionalJurisdictionEntity,
  type ProfessionalPracticeAreaEntity,
  type ProfessionalProfileEntity,
  type ReciprocitySnapshotEntity,
  type ReferralAssignmentEntity,
  type ReferralEscalationEntity,
  type ReferralFeedbackEntity,
  type ReferralRequestEntity,
} from '@mj-biz-apps/referrals-entities';
import type { ReferralsWidgetReader } from './referrals-widget-reader.js';

export const REFERRALS_ENTITIES = {
  ReferralRequests: 'MJ_BizApps_Referrals: Referral Requests',
  ReferralAssignments: 'MJ_BizApps_Referrals: Referral Assignments',
  ReferralEscalations: 'MJ_BizApps_Referrals: Referral Escalations',
  ReferralFeedbacks: 'MJ_BizApps_Referrals: Referral Feedbacks',
  ProfessionalProfiles: 'MJ_BizApps_Referrals: Professional Profiles',
  ProfessionalCredentials: 'MJ_BizApps_Referrals: Professional Credentials',
  ProfessionalPracticeAreas: 'MJ_BizApps_Referrals: Professional Practice Areas',
  ProfessionalJurisdictions: 'MJ_BizApps_Referrals: Professional Jurisdictions',
  ReciprocitySnapshots: 'MJ_BizApps_Referrals: Reciprocity Snapshots',
} as const;

export const MS_PER_MINUTE = 60_000;
export const MS_PER_HOUR = 60 * MS_PER_MINUTE;
export const MS_PER_DAY = 24 * MS_PER_HOUR;
export const SLA_URGENT_THRESHOLD_MS = 2 * MS_PER_HOUR;
export const ESCALATION_BREACH_WINDOW_DAYS = 7;

export type AnalyticsPeriodKey = '30d' | '90d' | 'all';

export interface PendingOfferItem {
  AssignmentID: string;
  ReferralRequestID: string;
  RequestNumber: string | null;
  MatterTitle: string | null;
  CascadeOrder: number;
  MatchScore: number;
  ConflictStatus: ReferralAssignmentEntity['ConflictStatus'];
  SLADeadlineAt: Date | string | null;
  Urgent: boolean;
}

export interface PendingOffersWidgetData {
  HasProfile: boolean;
  ProfileID: string | null;
  ProfileName: string | null;
  ReadinessScore: number | null;
  ActiveReferralCount: number;
  MaxConcurrentReferrals: number;
  Offers: PendingOfferItem[];
}

export interface OpsKpiWidgetData {
  TotalRequests: number;
  OfferedCount: number;
  AcceptedCount: number;
  ExhaustedCount: number;
  AcceptanceRatePct: number;
  AverageCascadeStep: number;
  ConflictRejectionCount: number;
  ExpiredAssignmentCount: number;
  OpenEscalationCount: number;
}

export interface SupplyDemandGapWidgetRow {
  PracticeAreaID: string;
  PracticeAreaName: string;
  JurisdictionID: string;
  JurisdictionName: string;
  VerifiedSupply: number;
  OpenDemand: number;
  ExhaustedDemand: number;
  GapStatus: 'Surplus' | 'Balanced' | 'Deficit';
}

export interface EscalationQueueWidgetItem {
  EscalationID: string;
  ReferralRequestID: string;
  RequestNumber: string;
  MatterTitle: string;
  SeekerName: string;
  EscalationLevel: number;
  TriggerType: ReferralEscalationEntity['TriggerType'];
  Status: ReferralEscalationEntity['Status'];
  RecommendedAction: ReferralEscalationEntity['RecommendedAction'];
  LinkedTaskID: string | null;
  RaisedAt: Date | string;
  SLADeadlineAt: Date | string | null;
  CountdownText: string;
}

export interface EscalationQueueWidgetData {
  OpenCount: number;
  BreachesLast7Days: number;
  ExhaustedRequestCount: number;
  Items: EscalationQueueWidgetItem[];
}

export interface ReciprocityLeaderboardWidgetRow {
  ProfessionalProfileID: string;
  DisplayName: string;
  ReadinessScore: number;
  Sent: number;
  Received: number;
  Accepted: number;
  Resolved: number;
  AcceptanceRatePct: number;
  SLABreachCount: number;
  ReciprocityIndex: number;
}

export interface ReciprocityLeaderboardWidgetData {
  QuarterLabel: string;
  AvgAcceptanceRatePct: number;
  TotalSlaBreaches: number;
  Rows: ReciprocityLeaderboardWidgetRow[];
}

export interface AnalyticsFunnelStage {
  StageName: string;
  Count: number;
  RatePct: number;
}

export interface AnalyticsSnapshotWidgetData {
  Period: AnalyticsPeriodKey;
  TotalRequests: number;
  CompletedRequests: number;
  AcceptanceRatePct: number;
  MedianResponseHours: number | null;
  AverageRating: number | null;
  FeedbackCount: number;
  AverageMatchScore: number | null;
  ConflictClearanceRatePct: number;
  Funnel: AnalyticsFunnelStage[];
}

export interface CredentialVerificationWidgetItem {
  CredentialID: string;
  ProfessionalProfileID: string;
  ProfileName: string;
  CredentialCode: string;
  CredentialName: string;
  ProviderKey: string;
  VerificationStatus: ProfessionalCredentialEntity['VerificationStatus'];
  ExpiresAt: Date | string | null;
}

export function FormatSlaCountdown(
  deadline: Date | string | null | undefined,
  nowMs: number = Date.now(),
): string {
  if (!deadline) {
    return 'No SLA';
  }
  const diffMs = new Date(deadline).getTime() - nowMs;
  if (!Number.isFinite(diffMs)) {
    return 'No SLA';
  }
  if (diffMs <= 0) {
    return 'Expired';
  }
  const totalMinutes = Math.floor(diffMs / MS_PER_MINUTE);
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  return hours > 0 ? `${hours}h ${minutes}m left` : `${minutes}m left`;
}

export function IsSlaUrgent(
  deadline: Date | string | null | undefined,
  nowMs: number = Date.now(),
): boolean {
  if (!deadline) {
    return false;
  }
  const diffMs = new Date(deadline).getTime() - nowMs;
  return Number.isFinite(diffMs) && diffMs <= SLA_URGENT_THRESHOLD_MS;
}

export function FormatEscalationCountdown(
  raisedAt: Date | string,
  slaDeadlineAt: Date | string | null | undefined,
  nowMs: number = Date.now(),
): string {
  if (slaDeadlineAt) {
    const deadlineMs = new Date(slaDeadlineAt).getTime();
    if (Number.isFinite(deadlineMs)) {
      const diffMs = deadlineMs - nowMs;
      const absMs = Math.abs(diffMs);
      const hours = Math.floor(absMs / MS_PER_HOUR);
      const minutes = Math.floor((absMs % MS_PER_HOUR) / MS_PER_MINUTE);
      return diffMs >= 0 ? `SLA in ${hours}h ${minutes}m` : `SLA breached ${hours}h ${minutes}m ago`;
    }
  }
  const triggeredMs = new Date(raisedAt).getTime();
  if (!Number.isFinite(triggeredMs)) {
    return 'Active';
  }
  const elapsedMs = Math.max(0, nowMs - triggeredMs);
  const hours = Math.floor(elapsedMs / MS_PER_HOUR);
  const minutes = Math.floor((elapsedMs % MS_PER_HOUR) / MS_PER_MINUTE);
  return `Triggered ${hours}h ${minutes}m ago`;
}

export function FormatQuarterLabel(period: ReciprocityPeriod): string {
  const quarterNumber = Math.floor(period.Start.getUTCMonth() / 3) + 1;
  return `Q${quarterNumber} ${period.Start.getUTCFullYear()}`;
}

export function ComputeOpsKpis(
  requests: readonly ReferralRequestEntity[],
  assignments: readonly ReferralAssignmentEntity[],
  escalations: readonly ReferralEscalationEntity[],
): OpsKpiWidgetData {
  const offeredCount = assignments.filter((a) => a.Status === 'Offered').length;
  const acceptedRequests = requests.filter((r) => r.Status === 'Accepted' || r.Status === 'Completed');
  const acceptedCount = acceptedRequests.length;
  const exhaustedCount = requests.filter((r) => r.Status === 'Exhausted').length;
  const conflictRejectionCount = assignments.filter((a) => a.Status === 'ConflictRejected').length;
  const expiredAssignmentCount = assignments.filter((a) => a.Status === 'Expired').length;
  const openEscalationCount = escalations.filter(
    (e) => e.Status === 'Open' || e.Status === 'Acknowledged',
  ).length;
  const routedOrDone = requests.filter((r) => r.Status !== 'Draft').length;
  const acceptanceRatePct = routedOrDone === 0 ? 0 : (acceptedCount / routedOrDone) * 100;
  const averageCascadeStep =
    acceptedRequests.length === 0
      ? 0
      : acceptedRequests.reduce((sum, r) => sum + (r.CurrentCascadeStep || 1), 0) /
        acceptedRequests.length;

  return {
    TotalRequests: requests.length,
    OfferedCount: offeredCount,
    AcceptedCount: acceptedCount,
    ExhaustedCount: exhaustedCount,
    AcceptanceRatePct: acceptanceRatePct,
    AverageCascadeStep: averageCascadeStep,
    ConflictRejectionCount: conflictRejectionCount,
    ExpiredAssignmentCount: expiredAssignmentCount,
    OpenEscalationCount: openEscalationCount,
  };
}

export function ComputeSupplyDemandGaps(
  requests: readonly ReferralRequestEntity[],
  profiles: readonly ProfessionalProfileEntity[],
  practiceAreas: readonly PracticeAreaEntity[],
  jurisdictions: readonly JurisdictionEntity[],
  practiceLinks: readonly ProfessionalPracticeAreaEntity[],
  jurisdictionLinks: readonly ProfessionalJurisdictionEntity[],
): SupplyDemandGapWidgetRow[] {
  const verifiedIds = new Set(
    profiles
      .filter((p) => p.IsActive && p.VerificationStatus === 'Verified')
      .map((p) => p.ID.toLowerCase()),
  );
  const pairs = new Map<string, { paId: string; jurId: string }>();

  for (const req of requests) {
    const key = `${req.PracticeAreaID.toLowerCase()}:${req.JurisdictionID.toLowerCase()}`;
    if (!pairs.has(key)) {
      pairs.set(key, { paId: req.PracticeAreaID, jurId: req.JurisdictionID });
    }
  }

  const rows: SupplyDemandGapWidgetRow[] = [];
  for (const pair of pairs.values()) {
    const paName = practiceAreas.find((pa) => UUIDsEqual(pa.ID, pair.paId))?.Name ?? pair.paId;
    const jurName = jurisdictions.find((j) => UUIDsEqual(j.ID, pair.jurId))?.Name ?? pair.jurId;

    const paPros = new Set(
      practiceLinks
        .filter((l) => UUIDsEqual(l.PracticeAreaID, pair.paId))
        .map((l) => l.ProfessionalProfileID.toLowerCase()),
    );
    const verifiedSupply = jurisdictionLinks.filter(
      (l) =>
        UUIDsEqual(l.JurisdictionID, pair.jurId) &&
        l.StandingStatus === 'GoodStanding' &&
        paPros.has(l.ProfessionalProfileID.toLowerCase()) &&
        verifiedIds.has(l.ProfessionalProfileID.toLowerCase()),
    ).length;

    const matchingReqs = requests.filter(
      (r) => UUIDsEqual(r.PracticeAreaID, pair.paId) && UUIDsEqual(r.JurisdictionID, pair.jurId),
    );
    const openDemand = matchingReqs.filter((r) => r.Status === 'Submitted' || r.Status === 'Routed').length;
    const exhaustedDemand = matchingReqs.filter((r) => r.Status === 'Exhausted').length;

    const gapStatus: SupplyDemandGapWidgetRow['GapStatus'] =
      exhaustedDemand > 0 || verifiedSupply < openDemand
        ? 'Deficit'
        : verifiedSupply > openDemand + 1
          ? 'Surplus'
          : 'Balanced';

    rows.push({
      PracticeAreaID: pair.paId,
      PracticeAreaName: paName,
      JurisdictionID: pair.jurId,
      JurisdictionName: jurName,
      VerifiedSupply: verifiedSupply,
      OpenDemand: openDemand,
      ExhaustedDemand: exhaustedDemand,
      GapStatus: gapStatus,
    });
  }

  return rows.sort((a, b) => b.ExhaustedDemand - a.ExhaustedDemand || b.OpenDemand - a.OpenDemand);
}

export function ComputeReciprocityRows(
  snapshots: readonly ReciprocitySnapshotEntity[],
  profiles: readonly ProfessionalProfileEntity[],
): ReciprocityLeaderboardWidgetRow[] {
  const profilesById = new Map<string, ProfessionalProfileEntity>();
  for (const profile of profiles) {
    profilesById.set(profile.ID.toLowerCase(), profile);
  }
  return snapshots
    .map((s) => {
      const profile = profilesById.get(s.ProfessionalProfileID.toLowerCase());
      return {
        ProfessionalProfileID: s.ProfessionalProfileID,
        DisplayName: profile?.DisplayName ?? s.ProfessionalProfileID,
        ReadinessScore: profile?.ReadinessScore ?? 0,
        Sent: s.ReferralsSent,
        Received: s.ReferralsReceived,
        Accepted: s.ReferralsAccepted,
        Resolved: s.ReferralsResolved,
        AcceptanceRatePct: s.AcceptanceRate * 100,
        SLABreachCount: s.SLABreachCount,
        ReciprocityIndex: s.ReciprocityIndex,
      };
    })
    .sort((a, b) => b.ReciprocityIndex - a.ReciprocityIndex);
}

export function ComputeAnalyticsSnapshot(
  period: AnalyticsPeriodKey,
  requests: readonly ReferralRequestEntity[],
  assignments: readonly ReferralAssignmentEntity[],
  feedbacks: readonly ReferralFeedbackEntity[],
  nowMs: number = Date.now(),
): AnalyticsSnapshotWidgetData {
  const cutoffMs =
    period === '30d'
      ? nowMs - 30 * MS_PER_DAY
      : period === '90d'
        ? nowMs - 90 * MS_PER_DAY
        : null;

  const filteredRequests =
    cutoffMs === null
      ? requests
      : requests.filter((r) => {
          const ts = r.SubmittedAt ? new Date(r.SubmittedAt).getTime() : NaN;
          return Number.isFinite(ts) && ts >= cutoffMs;
        });
  const reqIds = new Set(filteredRequests.map((r) => r.ID.toLowerCase()));
  const filteredAssignments =
    cutoffMs === null
      ? assignments
      : assignments.filter((a) => reqIds.has(a.ReferralRequestID.toLowerCase()));
  const filteredFeedbacks =
    cutoffMs === null
      ? feedbacks
      : feedbacks.filter((f) => reqIds.has(f.ReferralRequestID.toLowerCase()));

  const totalRequests = filteredRequests.length;
  const routedCount = filteredRequests.filter((r) => r.Status !== 'Draft').length;
  const acceptedCount = filteredRequests.filter(
    (r) => r.Status === 'Accepted' || r.Status === 'InProgress' || r.Status === 'Completed',
  ).length;
  const completedRequests = filteredRequests.filter((r) => r.Status === 'Completed').length;

  const responseHours = filteredAssignments
    .map((a) => a.ResponseHours)
    .filter((h): h is number => h != null && Number.isFinite(h))
    .sort((a, b) => a - b);
  const medianResponseHours =
    responseHours.length === 0
      ? null
      : responseHours.length % 2 === 1
        ? responseHours[Math.floor(responseHours.length / 2)]
        : (responseHours[responseHours.length / 2 - 1] + responseHours[responseHours.length / 2]) / 2;

  const averageRating =
    filteredFeedbacks.length === 0
      ? null
      : filteredFeedbacks.reduce((sum, f) => sum + f.Rating, 0) / filteredFeedbacks.length;

  const averageMatchScore =
    filteredAssignments.length === 0
      ? null
      : filteredAssignments.reduce((sum, a) => sum + a.MatchScore, 0) / filteredAssignments.length;

  const conflictChecked = filteredAssignments.filter((a) => a.ConflictStatus !== 'Pending');
  const clearedCount = conflictChecked.filter(
    (a) => a.ConflictStatus === 'Cleared' || a.ConflictStatus === 'Waived',
  ).length;
  const conflictClearanceRatePct =
    conflictChecked.length === 0 ? 100 : (clearedCount / conflictChecked.length) * 100;

  const denominator = totalRequests === 0 ? 1 : totalRequests;
  const funnel: AnalyticsFunnelStage[] = [
    { StageName: 'Submitted', Count: totalRequests, RatePct: totalRequests === 0 ? 0 : 100 },
    { StageName: 'Routed', Count: routedCount, RatePct: (routedCount / denominator) * 100 },
    { StageName: 'Accepted', Count: acceptedCount, RatePct: (acceptedCount / denominator) * 100 },
    { StageName: 'Completed', Count: completedRequests, RatePct: (completedRequests / denominator) * 100 },
  ];

  return {
    Period: period,
    TotalRequests: totalRequests,
    CompletedRequests: completedRequests,
    AcceptanceRatePct: routedCount === 0 ? 0 : (acceptedCount / routedCount) * 100,
    MedianResponseHours: medianResponseHours,
    AverageRating: averageRating,
    FeedbackCount: filteredFeedbacks.length,
    AverageMatchScore: averageMatchScore,
    ConflictClearanceRatePct: conflictClearanceRatePct,
    Funnel: funnel,
  };
}

export async function LoadPendingOffersWidgetData(
  reader: ReferralsWidgetReader,
  nowMs: number = Date.now(),
): Promise<PendingOffersWidgetData> {
  const userId = reader.CurrentUserId;
  if (!userId) {
    return {
      HasProfile: false,
      ProfileID: null,
      ProfileName: null,
      ReadinessScore: null,
      ActiveReferralCount: 0,
      MaxConcurrentReferrals: 0,
      Offers: [],
    };
  }
  const safeUserId = AssertValidUUID(userId, 'CurrentUser.ID');
  const profiles = await reader.RunSingle<ProfessionalProfileEntity>({
    EntityName: REFERRALS_ENTITIES.ProfessionalProfiles,
    ExtraFilter: `UserID = '${safeUserId}' AND IsActive = 1`,
    MaxRows: 1,
    ResultType: 'simple',
  });
  const profile = profiles[0] ?? null;
  if (!profile) {
    // Fail-closed for users not linked to an active professional profile.
    return {
      HasProfile: false,
      ProfileID: null,
      ProfileName: null,
      ReadinessScore: null,
      ActiveReferralCount: 0,
      MaxConcurrentReferrals: 0,
      Offers: [],
    };
  }

  const safeProfileId = AssertValidUUID(profile.ID, 'ProfessionalProfileID');
  const assignments = await reader.RunSingle<ReferralAssignmentEntity>({
    EntityName: REFERRALS_ENTITIES.ReferralAssignments,
    ExtraFilter: `ProfessionalProfileID = '${safeProfileId}' AND Status = 'Offered'`,
    OrderBy: 'SLADeadlineAt ASC',
    ResultType: 'simple',
  });

  const requestMap = new Map<string, ReferralRequestEntity>();
  if (assignments.length > 0) {
    const safeRequestIds = [...new Set(assignments.map((a) => `'${AssertValidUUID(a.ReferralRequestID, 'ReferralRequestID')}'`))];
    const requests = await reader.RunSingle<ReferralRequestEntity>({
      EntityName: REFERRALS_ENTITIES.ReferralRequests,
      ExtraFilter: `ID IN (${safeRequestIds.join(', ')})`,
      ResultType: 'simple',
    });
    for (const req of requests) {
      requestMap.set(req.ID.toLowerCase(), req);
    }
  }

  return {
    HasProfile: true,
    ProfileID: profile.ID,
    ProfileName: profile.DisplayName,
    ReadinessScore: profile.ReadinessScore,
    ActiveReferralCount: profile.ActiveReferralCount,
    MaxConcurrentReferrals: profile.MaxConcurrentReferrals,
    Offers: assignments.map((a) => {
      const req = requestMap.get(a.ReferralRequestID.toLowerCase());
      return {
        AssignmentID: a.ID,
        ReferralRequestID: a.ReferralRequestID,
        RequestNumber: req?.RequestNumber ?? null,
        MatterTitle: req?.MatterTitle ?? null,
        CascadeOrder: a.CascadeOrder,
        MatchScore: a.MatchScore,
        ConflictStatus: a.ConflictStatus,
        SLADeadlineAt: a.SLADeadlineAt,
        Urgent: IsSlaUrgent(a.SLADeadlineAt, nowMs),
      };
    }),
  };
}

export async function LoadOpsKpiWidgetData(
  reader: ReferralsWidgetReader,
): Promise<OpsKpiWidgetData> {
  const results = await reader.RunBatch([
    { EntityName: REFERRALS_ENTITIES.ReferralRequests, ResultType: 'simple' },
    { EntityName: REFERRALS_ENTITIES.ReferralAssignments, ResultType: 'simple' },
    { EntityName: REFERRALS_ENTITIES.ReferralEscalations, ResultType: 'simple' },
  ]);
  const requests = (results[0]?.Results ?? []) as ReferralRequestEntity[];
  const assignments = (results[1]?.Results ?? []) as ReferralAssignmentEntity[];
  const escalations = (results[2]?.Results ?? []) as ReferralEscalationEntity[];
  return ComputeOpsKpis(requests, assignments, escalations);
}

export async function LoadSupplyDemandGapsWidgetData(
  reader: ReferralsWidgetReader,
): Promise<SupplyDemandGapWidgetRow[]> {
  const [, results] = await Promise.all([
    ReferralsEngineBase.Instance.Config(false, reader.CurrentUser, reader.Provider),
    reader.RunBatch([
      { EntityName: REFERRALS_ENTITIES.ReferralRequests, ResultType: 'simple' },
      { EntityName: REFERRALS_ENTITIES.ProfessionalProfiles, ExtraFilter: 'IsActive = 1', ResultType: 'simple' },
      { EntityName: REFERRALS_ENTITIES.ProfessionalPracticeAreas, ResultType: 'simple' },
      { EntityName: REFERRALS_ENTITIES.ProfessionalJurisdictions, ResultType: 'simple' },
    ]),
  ]);

  const requests = (results[0]?.Results ?? []) as ReferralRequestEntity[];
  const profiles = (results[1]?.Results ?? []) as ProfessionalProfileEntity[];
  const practiceLinks = (results[2]?.Results ?? []) as ProfessionalPracticeAreaEntity[];
  const jurisdictionLinks = (results[3]?.Results ?? []) as ProfessionalJurisdictionEntity[];

  return ComputeSupplyDemandGaps(
    requests,
    profiles,
    [...ReferralsEngineBase.Instance.ActivePracticeAreas],
    [...ReferralsEngineBase.Instance.ActiveJurisdictions],
    practiceLinks,
    jurisdictionLinks,
  );
}

export async function LoadEscalationQueueWidgetData(
  reader: ReferralsWidgetReader,
  nowMs: number = Date.now(),
): Promise<EscalationQueueWidgetData> {
  const results = await reader.RunBatch([
    {
      EntityName: REFERRALS_ENTITIES.ReferralEscalations,
      ExtraFilter: "Status = 'Open' OR Status = 'Acknowledged'",
      OrderBy: 'EscalationLevel DESC, RaisedAt ASC',
      ResultType: 'simple',
    },
    {
      EntityName: REFERRALS_ENTITIES.ReferralEscalations,
      ExtraFilter: "TriggerType = 'SLABreach'",
      ResultType: 'simple',
    },
    {
      EntityName: REFERRALS_ENTITIES.ReferralRequests,
      ExtraFilter: "Status = 'Exhausted'",
      ResultType: 'simple',
    },
  ]);

  const escalations = (results[0]?.Results ?? []) as ReferralEscalationEntity[];
  const breaches = (results[1]?.Results ?? []) as ReferralEscalationEntity[];
  const exhaustedCount = results[2]?.Results?.length ?? 0;

  const breachCutoffMs = nowMs - ESCALATION_BREACH_WINDOW_DAYS * MS_PER_DAY;
  const breachesLast7Days = breaches.filter((b) => new Date(b.RaisedAt).getTime() >= breachCutoffMs).length;

  const requestMap = new Map<string, ReferralRequestEntity>();
  const assignmentMap = new Map<string, ReferralAssignmentEntity>();

  if (escalations.length > 0) {
    const requestIds = [
      ...new Set(escalations.map((e) => `'${AssertValidUUID(e.ReferralRequestID, 'ReferralRequestID')}'`)),
    ];
    const assignmentIds = [
      ...new Set(
        escalations
          .filter((e): e is ReferralEscalationEntity & { ReferralAssignmentID: string } => Boolean(e.ReferralAssignmentID))
          .map((e) => `'${AssertValidUUID(e.ReferralAssignmentID, 'ReferralAssignmentID')}'`),
      ),
    ];

    const relatedQueries: RunViewParams[] = [
      {
        EntityName: REFERRALS_ENTITIES.ReferralRequests,
        ExtraFilter: `ID IN (${requestIds.join(', ')})`,
        ResultType: 'simple',
      },
    ];
    if (assignmentIds.length > 0) {
      relatedQueries.push({
        EntityName: REFERRALS_ENTITIES.ReferralAssignments,
        ExtraFilter: `ID IN (${assignmentIds.join(', ')})`,
        ResultType: 'simple',
      });
    }

    const relatedResults = await reader.RunBatch(relatedQueries);
    for (const req of (relatedResults[0]?.Results ?? []) as ReferralRequestEntity[]) {
      requestMap.set(req.ID.toLowerCase(), req);
    }
    if (assignmentIds.length > 0) {
      for (const a of (relatedResults[1]?.Results ?? []) as ReferralAssignmentEntity[]) {
        assignmentMap.set(a.ID.toLowerCase(), a);
      }
    }
  }

  return {
    OpenCount: escalations.length,
    BreachesLast7Days: breachesLast7Days,
    ExhaustedRequestCount: exhaustedCount,
    Items: escalations.map((esc) => {
      const req = requestMap.get(esc.ReferralRequestID.toLowerCase());
      const assignment = esc.ReferralAssignmentID
        ? assignmentMap.get(esc.ReferralAssignmentID.toLowerCase())
        : undefined;
      return {
        EscalationID: esc.ID,
        ReferralRequestID: esc.ReferralRequestID,
        RequestNumber: req?.RequestNumber ?? esc.ReferralRequestID,
        MatterTitle: req?.MatterTitle ?? '',
        SeekerName: req?.SeekerName ?? '',
        EscalationLevel: esc.EscalationLevel,
        TriggerType: esc.TriggerType,
        Status: esc.Status,
        RecommendedAction: esc.RecommendedAction,
        LinkedTaskID: esc.LinkedTaskID,
        RaisedAt: esc.RaisedAt,
        SLADeadlineAt: assignment?.SLADeadlineAt ?? null,
        CountdownText: FormatEscalationCountdown(esc.RaisedAt, assignment?.SLADeadlineAt, nowMs),
      };
    }),
  };
}

export async function LoadReciprocityLeaderboardWidgetData(
  reader: ReferralsWidgetReader,
  period: ReciprocityPeriod = CurrentUtcQuarter(),
): Promise<ReciprocityLeaderboardWidgetData> {
  const periodStartIso = period.Start.toISOString().slice(0, 10);
  const periodEndIso = period.End.toISOString().slice(0, 10);
  const snapshots = await reader.RunSingle<ReciprocitySnapshotEntity>({
    EntityName: REFERRALS_ENTITIES.ReciprocitySnapshots,
    ExtraFilter: `PeriodStart = '${periodStartIso}' AND PeriodEnd = '${periodEndIso}'`,
    OrderBy: 'ReciprocityIndex DESC',
    ResultType: 'simple',
  });

  if (snapshots.length === 0) {
    return {
      QuarterLabel: FormatQuarterLabel(period),
      AvgAcceptanceRatePct: 0,
      TotalSlaBreaches: 0,
      Rows: [],
    };
  }

  const profileIds = [
    ...new Set(snapshots.map((s) => `'${AssertValidUUID(s.ProfessionalProfileID, 'ProfessionalProfileID')}'`)),
  ];
  const profiles = await reader.RunSingle<ProfessionalProfileEntity>({
    EntityName: REFERRALS_ENTITIES.ProfessionalProfiles,
    ExtraFilter: `ID IN (${profileIds.join(', ')})`,
    ResultType: 'simple',
  });

  const rows = ComputeReciprocityRows(snapshots, profiles);
  const avgAcceptanceRatePct =
    rows.length === 0 ? 0 : rows.reduce((sum, r) => sum + r.AcceptanceRatePct, 0) / rows.length;
  const totalSlaBreaches = rows.reduce((sum, r) => sum + r.SLABreachCount, 0);

  return {
    QuarterLabel: FormatQuarterLabel(period),
    AvgAcceptanceRatePct: avgAcceptanceRatePct,
    TotalSlaBreaches: totalSlaBreaches,
    Rows: rows,
  };
}

export async function LoadAnalyticsSnapshotWidgetData(
  reader: ReferralsWidgetReader,
  period: AnalyticsPeriodKey = 'all',
  nowMs: number = Date.now(),
): Promise<AnalyticsSnapshotWidgetData> {
  const results = await reader.RunBatch([
    { EntityName: REFERRALS_ENTITIES.ReferralRequests, ResultType: 'simple' },
    { EntityName: REFERRALS_ENTITIES.ReferralAssignments, ResultType: 'simple' },
    { EntityName: REFERRALS_ENTITIES.ReferralFeedbacks, ResultType: 'simple' },
  ]);
  const requests = (results[0]?.Results ?? []) as ReferralRequestEntity[];
  const assignments = (results[1]?.Results ?? []) as ReferralAssignmentEntity[];
  const feedbacks = (results[2]?.Results ?? []) as ReferralFeedbackEntity[];
  return ComputeAnalyticsSnapshot(period, requests, assignments, feedbacks, nowMs);
}

export async function LoadCredentialVerificationQueueWidgetData(
  reader: ReferralsWidgetReader,
): Promise<CredentialVerificationWidgetItem[]> {
  const credentials = await reader.RunSingle<ProfessionalCredentialEntity>({
    EntityName: REFERRALS_ENTITIES.ProfessionalCredentials,
    ExtraFilter: "VerificationStatus = 'Pending'",
    OrderBy: 'ExpiresAt ASC',
    ResultType: 'simple',
  });
  if (credentials.length === 0) {
    return [];
  }

  const profileIds = [
    ...new Set(credentials.map((c) => `'${AssertValidUUID(c.ProfessionalProfileID, 'ProfessionalProfileID')}'`)),
  ];
  const profiles = await reader.RunSingle<ProfessionalProfileEntity>({
    EntityName: REFERRALS_ENTITIES.ProfessionalProfiles,
    ExtraFilter: `ID IN (${profileIds.join(', ')})`,
    ResultType: 'simple',
  });
  const profileMap = new Map<string, ProfessionalProfileEntity>();
  for (const profile of profiles) {
    profileMap.set(profile.ID.toLowerCase(), profile);
  }

  return credentials.map((c) => ({
    CredentialID: c.ID,
    ProfessionalProfileID: c.ProfessionalProfileID,
    ProfileName: profileMap.get(c.ProfessionalProfileID.toLowerCase())?.DisplayName ?? c.ProfessionalProfileID,
    CredentialCode: c.CredentialCode,
    CredentialName: c.CredentialName,
    ProviderKey: c.ProviderKey,
    VerificationStatus: c.VerificationStatus,
    ExpiresAt: c.ExpiresAt,
  }));
}
