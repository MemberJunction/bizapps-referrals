import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import {
  BaseEntity,
  IMetadataProvider,
  IRunViewProvider,
  RunViewParams,
  RunViewResult,
  UserInfo,
} from '@memberjunction/core';
import type {
  ConflictCheckPartyEntity,
  ProfessionalJurisdictionEntity,
  ProfessionalPracticeAreaEntity,
  ProfessionalProfileEntity,
  ReferralAssignmentEntity,
  ReferralFeedbackEntity,
  ReferralOutcomeEntity,
  ReferralRequestEntity,
  ReferralTierEntity,
} from '@mj-biz-apps/referrals-entities';
import {
  BaseNotificationCardDriverLike,
  BaseReferralsNotificationTransport,
  CascadeRoutingService,
  ConcurrencyConflictError,
  InvalidLifecycleStateError,
  NotificationFeedRecord,
  NotificationPayloadMap,
  ParseReferralAssignmentPayload,
  REFERRALS_APPLICATION_ID,
  REFERRALS_NOTIFICATION_TYPES,
  REFERRALS_NOTIFICATION_TYPE_IDS,
  REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
  ReferralAssignmentCardDriver,
  ReferralCredentialService,
  ReferralsNotificationService,
  RegisterReferralAssignmentCardDriver,
  SendReferralsNotificationParams,
} from '../index.js';

const TIER_ID = '10000000-0000-4000-8000-000000000001';
const PA_ID = '10000000-0000-4000-8000-000000000002';
const JUR_ID = '10000000-0000-4000-8000-000000000003';
const REQ_ID = '20000000-0000-4000-8000-000000000001';
const ASSIGN_1_ID = '30000000-0000-4000-8000-000000000001';
const ASSIGN_2_ID = '30000000-0000-4000-8000-000000000002';
const PRO_1_ID = '40000000-0000-4000-8000-000000000001';
const PRO_2_ID = '40000000-0000-4000-8000-000000000002';
const REFERRING_PRO_ID = '40000000-0000-4000-8000-000000000009';
const PRO_1_USER_ID = '50000000-0000-4000-8000-000000000001';
const PRO_2_USER_ID = '50000000-0000-4000-8000-000000000002';
const REFERRING_USER_ID = '50000000-0000-4000-8000-000000000009';
const COORD_USER_ID = '50000000-0000-4000-8000-000000000010';
const ADMIN_USER_ID = '50000000-0000-4000-8000-000000000011';
const PERSON_2_ID = '60000000-0000-4000-8000-000000000002';

function makeUser(id: string, roles: string[] = ['Member'], email = 'user@example.com'): UserInfo {
  return new UserInfo(undefined, {
    ID: id,
    Name: `User ${id.slice(-2)}`,
    Email: email,
    UserRoles: roles.map((Role) => ({
      UserID: id,
      RoleID: '00000000-0000-0000-0000-000000000001',
      Role,
    })),
  });
}

class RecordingTransport extends BaseReferralsNotificationTransport {
  public readonly Sent: SendReferralsNotificationParams[] = [];

  public override async SendNotification(params: SendReferralsNotificationParams) {
    this.Sent.push(params);
    return { success: true, inAppNotificationId: `notif-${this.Sent.length}` };
  }
}

interface NotificationRowSpy {
  ID: string;
  ResourceRecordID: string;
  NotificationType: string;
  ActionCompletedAt: Date | null;
  SavedCount: number;
}

function makeMockNotificationEntity(row: NotificationRowSpy): BaseEntity {
  return {
    Get: (field: string) => {
      if (field === 'NotificationType') return row.NotificationType;
      if (field === 'ActionCompletedAt') return row.ActionCompletedAt;
      return null;
    },
    Set: (field: string, value: Date | string | null) => {
      if (field === 'ActionCompletedAt') {
        row.ActionCompletedAt = value as Date;
      }
    },
    Save: async () => {
      row.SavedCount++;
      return true;
    },
  } as object as BaseEntity;
}

function collectTsFiles(dir: string): string[] {
  const out: string[] = [];
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry);
    if (entry === '__tests__' || entry === 'generated' || entry === 'node_modules' || entry === 'dist') {
      continue;
    }
    const st = statSync(full);
    if (st.isDirectory()) {
      out.push(...collectTsFiles(full));
    } else if (entry.endsWith('.ts')) {
      out.push(full);
    }
  }
  return out;
}

describe('ReferralsNotificationService & Cascade/Feedback Notification Triggers', () => {
  afterEach(() => {
    ReferralsNotificationService.SetTransportForTesting(null);
    ReferralsNotificationService.SetSystemUserResolver(null);
  });

  it('NotifyAssignmentOffered emits High/NeedsAction notification with privacy-safe payload (no seeker email/phone)', async () => {
    const transport = new RecordingTransport();
    ReferralsNotificationService.SetTransportForTesting(transport);

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          const pro = {
            ID: PRO_1_ID,
            UserID: PRO_1_USER_ID,
            PersonID: null,
            DisplayName: 'Alice Counsel',
            Load: async (id: string) => id.toLowerCase() === PRO_1_ID.toLowerCase(),
          } as object as ProfessionalProfileEntity;
          return pro as object as T;
        }
        throw new Error(`Unexpected GetEntityObject('${entityName}')`);
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ_BizApps_Referrals: Conflict Check Parties') {
          return {
            Success: true,
            Results: [
              {
                ID: '70000000-0000-4000-8000-000000000001',
                ReferralRequestID: REQ_ID,
                PartyName: 'Acme Rival Corp',
                PartyRole: 'Adverse',
                OrganizationName: 'Acme Holdings',
              } as ConflictCheckPartyEntity,
            ] as object as T[],
          } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async <T>(params: RunViewParams[]) =>
        Promise.all(params.map(() => Promise.resolve({ Success: true, Results: [] as T[] } as RunViewResult<T>))),
    } as object as IMetadataProvider & IRunViewProvider;

    const assignment = {
      ID: ASSIGN_1_ID,
      ReferralRequestID: REQ_ID,
      ProfessionalProfileID: PRO_1_ID,
      CascadeOrder: 1,
      MatchScore: 92.5,
      ConflictStatus: 'Cleared',
      Status: 'Offered',
      SLADeadlineAt: new Date('2026-12-31T23:59:59.000Z'),
    } as ReferralAssignmentEntity;

    const request = {
      ID: REQ_ID,
      RequestNumber: 'REF-2026-0042',
      SeekerName: 'Jane Seeker',
      SeekerEmail: 'jane.private@secret-client.com',
      SeekerPhone: '555-867-5309',
      SeekerCompany: 'Fromage Labs',
      MatterTitle: 'Cross-Border Cheese Export Compliance',
      MatterSummary: 'Need regulatory representation for EU export inspection.',
      PracticeArea: 'Regulatory Law',
      Jurisdiction: 'New York',
      UrgencyLevel: 'Urgent',
      RequiresProBono: false,
    } as ReferralRequestEntity;

    const res = await ReferralsNotificationService.NotifyAssignmentOffered({
      assignment,
      request,
      contextUser: makeUser(COORD_USER_ID, ['Coordinator']),
      provider,
    });

    expect(res.success).toBe(true);
    expect(transport.Sent).toHaveLength(1);
    const notice = transport.Sent[0];
    expect(notice.userId).toBe(PRO_1_USER_ID);
    expect(notice.typeNameOrId).toBe(REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED);
    expect(notice.priority).toBe('High');
    expect(notice.needsAction).toBe(true);
    expect(notice.resourceRecordId).toBe(ASSIGN_1_ID);
    expect(notice.sourceApplicationId).toBe(REFERRALS_APPLICATION_ID);

    // Email-safe title and message must NOT embed seeker-authored MatterTitle or MatterSummary
    expect(notice.title).not.toContain('Cross-Border Cheese Export Compliance');
    expect(notice.title).toContain('REF-2026-0042');
    expect(notice.title).toContain('Regulatory Law');
    expect(notice.message).not.toContain('Need regulatory representation for EU export inspection.');
    expect(notice.message).toContain('Regulatory Law');

    // resourceConfiguration is passed as a plain object (never double-JSON-stringified)
    expect(typeof notice.resourceConfiguration).toBe('object');
    const payload = notice.resourceConfiguration as NotificationPayloadMap;
    expect(payload['matterTitle']).toBe('Cross-Border Cheese Export Compliance');
    const rawConfig = JSON.stringify(payload);
    expect(rawConfig).not.toContain('jane.private@secret-client.com');
    expect(rawConfig).not.toContain('555-867-5309');

    expect(payload['cardDriver']).toBe(REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY);
    expect(payload['assignmentId']).toBe(ASSIGN_1_ID);
    expect(payload['referralId']).toBe(REQ_ID);
    expect(payload['practiceArea']).toBe('Regulatory Law');
    expect(payload['jurisdiction']).toBe('New York');
    expect(payload['expiresAt']).toBe('2026-12-31T23:59:59.000Z');
    expect(payload['conflictParties']).toEqual([
      { partyName: 'Acme Rival Corp', partyRole: 'Adverse', organizationName: 'Acme Holdings' },
    ]);
    expect(payload['clientInfo']).toEqual({
      clientName: 'Jane Seeker',
      companyName: 'Fromage Labs',
      requiresProBono: false,
      contactRedactedUntilAccepted: true,
    });

    // Missing ConflictStatus must fail closed to 'Pending', never 'Cleared'
    transport.Sent.length = 0;
    const unscreenedAssignment = { ...assignment, ConflictStatus: undefined } as object as ReferralAssignmentEntity;
    await ReferralsNotificationService.NotifyAssignmentOffered({
      assignment: unscreenedAssignment,
      request,
      contextUser: makeUser(COORD_USER_ID, ['Coordinator']),
      provider,
    });
    expect((transport.Sent[0].resourceConfiguration as NotificationPayloadMap)['conflictStatus']).toBe('Pending');
  });

  it('ResolveProfessionalUserId falls back to MJ_BizApps_Common: People.LinkedUserID when Profile.UserID is null', async () => {
    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>() =>
        ({
          ID: PRO_2_ID,
          UserID: null,
          PersonID: PERSON_2_ID,
          Load: async () => true,
        }) as object as T,
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ_BizApps_Common: People') {
          return { Success: true, Results: [{ LinkedUserID: PRO_2_USER_ID }] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const uid = await ReferralsNotificationService.ResolveProfessionalUserId(
      PRO_2_ID,
      makeUser(COORD_USER_ID),
      provider,
    );
    expect(uid).toBe(PRO_2_USER_ID);
  });

  it('RespondToAssignment rejects Accept when ConflictCheckAttested is omitted or false', async () => {
    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          return {
            ID: ASSIGN_1_ID,
            ReferralRequestID: REQ_ID,
            ProfessionalProfileID: PRO_1_ID,
            Status: 'Offered',
            Load: async () => true,
          } as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return {
            ID: PRO_1_ID,
            UserID: PRO_1_USER_ID,
            Load: async () => true,
          } as object as T;
        }
        throw new Error(`Unexpected '${entityName}'`);
      },
      RunView: async () => ({ Success: true, Results: [] }),
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    await expect(
      CascadeRoutingService.RespondToAssignment(
        {
          ReferralAssignmentID: ASSIGN_1_ID,
          Action: 'Accept',
          ConflictCheckAttested: false,
        },
        makeUser(PRO_1_USER_ID),
        provider,
      ),
    ).rejects.toThrow(InvalidLifecycleStateError);

    await expect(
      CascadeRoutingService.RespondToAssignment(
        {
          ReferralAssignmentID: ASSIGN_1_ID,
          Action: 'Accept',
        },
        makeUser(PRO_1_USER_ID),
        provider,
      ),
    ).rejects.toThrow(InvalidLifecycleStateError);
  });

  it('RespondToAssignment (Accept & Decline) stamps ActionCompletedAt on open assignment notifications and notifies next cascaded candidate on Decline', async () => {
    const transport = new RecordingTransport();
    ReferralsNotificationService.SetTransportForTesting(transport);

    const notificationRows: NotificationRowSpy[] = [
      {
        ID: '80000000-0000-4000-8000-000000000001',
        ResourceRecordID: ASSIGN_1_ID,
        NotificationType: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
        ActionCompletedAt: null,
        SavedCount: 0,
      },
    ];

    const assignments = new Map<string, ReferralAssignmentEntity>([
      [
        ASSIGN_1_ID.toLowerCase(),
        {
          ID: ASSIGN_1_ID,
          ReferralRequestID: REQ_ID,
          ProfessionalProfileID: PRO_1_ID,
          CascadeOrder: 1,
          Status: 'Offered',
          OfferedAt: new Date(Date.now() - 60_000),
          SLADeadlineAt: new Date(Date.now() + 8 * 60 * 60 * 1000),
          ConflictStatus: 'Cleared',
          MatchScore: 90,
        } as ReferralAssignmentEntity,
      ],
      [
        ASSIGN_2_ID.toLowerCase(),
        {
          ID: ASSIGN_2_ID,
          ReferralRequestID: REQ_ID,
          ProfessionalProfileID: PRO_2_ID,
          CascadeOrder: 2,
          Status: 'Queued',
          OfferedAt: null,
          SLADeadlineAt: null,
          ConflictStatus: 'Cleared',
          MatchScore: 84,
        } as ReferralAssignmentEntity,
      ],
    ]);

    const profiles = new Map<string, ProfessionalProfileEntity>([
      [
        PRO_1_ID.toLowerCase(),
        {
          ID: PRO_1_ID,
          UserID: PRO_1_USER_ID,
          DisplayName: 'Pro One',
          Email: 'pro1@example.com',
          IsActive: true,
          VerificationStatus: 'Verified',
          AvailabilityStatus: 'Available',
          ActiveReferralCount: 0,
          MaxConcurrentReferrals: 5,
          TotalAcceptedCount: 0,
          TotalCompletedCount: 0,
          AcceptsProBono: true,
        } as ProfessionalProfileEntity,
      ],
      [
        PRO_2_ID.toLowerCase(),
        {
          ID: PRO_2_ID,
          UserID: PRO_2_USER_ID,
          DisplayName: 'Pro Two',
          Email: 'pro2@example.com',
          IsActive: true,
          VerificationStatus: 'Verified',
          AvailabilityStatus: 'Available',
          ActiveReferralCount: 0,
          MaxConcurrentReferrals: 5,
          TotalAcceptedCount: 0,
          TotalCompletedCount: 0,
          AcceptsProBono: true,
        } as ProfessionalProfileEntity,
      ],
    ]);

    const requestRecord: ReferralRequestEntity = {
      ID: REQ_ID,
      RequestNumber: 'REF-2026-0099',
      SeekerName: 'Client Alpha',
      SeekerEmail: 'client@alpha.test',
      PracticeAreaID: PA_ID,
      JurisdictionID: JUR_ID,
      ReferralTierID: TIER_ID,
      MatterTitle: 'Trade Compliance Review',
      MatterSummary: 'Need customs tariff review.',
      UrgencyLevel: 'Standard',
      RequiresProBono: false,
      Status: 'Routed',
      CurrentCascadeStep: 1,
    } as ReferralRequestEntity;

    const tierRecord: ReferralTierEntity = {
      ID: TIER_ID,
      SLAResponseHours: 24,
      MaxCascadeAttempts: 3,
      UrgentSLAMultiplier: 0.5,
      EscalationWarningPercent: 75,
      MaxEscalationLevel: 2,
    } as ReferralTierEntity;

    const wrap = <T extends { ID: string }>(store: Map<string, T>) => {
      const entity = {} as T & { Load: (id: string) => Promise<boolean>; Save: () => Promise<boolean> };
      entity.Load = async (id: string) => {
        const found = store.get(id.toLowerCase());
        if (!found) return false;
        Object.assign(entity, found);
        return true;
      };
      entity.Save = async () => {
        store.set(entity.ID.toLowerCase(), { ...entity });
        return true;
      };
      return entity;
    };

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Referral Assignments') return wrap(assignments) as object as T;
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') return wrap(profiles) as object as T;
        if (entityName === 'MJ_BizApps_Referrals: Referral Requests') {
          const req = {
            ...requestRecord,
            Load: async (id: string) => id.toLowerCase() === REQ_ID.toLowerCase(),
            Save: async () => {
              Object.assign(requestRecord, req);
              return true;
            },
          };
          return req as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Referral Tiers') {
          return {
            ...tierRecord,
            Load: async (id: string) => id.toLowerCase() === TIER_ID.toLowerCase(),
          } as object as T;
        }
        throw new Error(`Unexpected GetEntityObject('${entityName}')`);
      },
      RunView: async <T>(params: RunViewParams) => {
        const filter = params.ExtraFilter ?? '';
        if (params.EntityName === 'MJ: User Notifications') {
          const matches = notificationRows
            .filter((n) => filter.toLowerCase().includes(n.ResourceRecordID.toLowerCase()) && n.ActionCompletedAt === null)
            .map(makeMockNotificationEntity);
          return { Success: true, Results: matches as object as T[] } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          if (filter.includes("Status = 'Queued'")) {
            const queued = Array.from(assignments.values())
              .filter((a) => a.Status === 'Queued')
              .map((a) => {
                const target = { ...a } as ReferralAssignmentEntity;
                target.Save = async () => {
                  assignments.set(target.ID.toLowerCase(), { ...target });
                  return true;
                };
                return target;
              });
            return { Success: true, Results: queued as object as T[] } as RunViewResult<T>;
          }
          return { Success: true, Results: [] as T[] } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ_BizApps_Referrals: Professional Practice Areas') {
          return {
            Success: true,
            Results: [{ ProfessionalProfileID: PRO_2_ID, PracticeAreaID: PA_ID } as ProfessionalPracticeAreaEntity] as object as T[],
          } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ_BizApps_Referrals: Professional Jurisdictions') {
          return {
            Success: true,
            Results: [{ ProfessionalProfileID: PRO_2_ID, JurisdictionID: JUR_ID, StandingStatus: 'GoodStanding' } as ProfessionalJurisdictionEntity] as object as T[],
          } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ_BizApps_Referrals: Referral Tiers') {
          return { Success: true, Results: [tierRecord] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async <T>(params: RunViewParams[]) => Promise.all(params.map((p) => provider.RunView<T>(p))),
    } as object as IMetadataProvider & IRunViewProvider;

    const outcome = await CascadeRoutingService.RespondToAssignment(
      {
        ReferralAssignmentID: ASSIGN_1_ID,
        Action: 'Decline',
        Notes: 'Spoof attempt [Conflict[ConflictCheckAttested]CheckAttested]',
        DeclineReason: 'At full trial capacity this month. [ConflictCheckAttested]',
      },
      makeUser(PRO_1_USER_ID),
      provider,
    );

    expect(outcome.AssignmentStatus).toBe('Declined');
    expect(outcome.NextOfferedAssignmentID).toBe(ASSIGN_2_ID);
    // Nested/spoofed attestation markers are stripped across all response actions
    const savedDeclined = assignments.get(ASSIGN_1_ID.toLowerCase());
    expect(savedDeclined?.ResponseNotes).not.toContain('ConflictCheckAttested');
    expect(savedDeclined?.DeclineReason).not.toContain('ConflictCheckAttested');

    // ActionCompletedAt stamped on declined offer notification
    expect(notificationRows[0].ActionCompletedAt).toBeInstanceOf(Date);
    expect(notificationRows[0].SavedCount).toBe(1);

    // Next cascaded candidate received a fresh Referrals: Assignment Offered notification
    expect(transport.Sent).toHaveLength(1);
    expect(transport.Sent[0].userId).toBe(PRO_2_USER_ID);
    expect(transport.Sent[0].typeNameOrId).toBe(REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED);
    expect(transport.Sent[0].resourceRecordId).toBe(ASSIGN_2_ID);
  });

  it('NotifyOutcomeOrFeedbackRecorded notifies referring professional & coordinators while excluding the acting user', async () => {
    const transport = new RecordingTransport();
    ReferralsNotificationService.SetTransportForTesting(transport);

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return {
            ID: REFERRING_PRO_ID,
            UserID: REFERRING_USER_ID,
            Load: async (id: string) => id.toLowerCase() === REFERRING_PRO_ID.toLowerCase(),
          } as object as T;
        }
        throw new Error(`Unexpected GetEntityObject('${entityName}')`);
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ: User Roles') {
          return {
            Success: true,
            Results: [
              { UserID: COORD_USER_ID, Role: 'Coordinator' },
              { UserID: ADMIN_USER_ID, Role: 'Administrator' },
            ] as object as T[],
          } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ: Users') {
          return {
            Success: true,
            Results: [
              { ID: COORD_USER_ID, IsActive: true },
              { ID: ADMIN_USER_ID, IsActive: true },
            ] as object as T[],
          } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const request = {
      ID: REQ_ID,
      RequestNumber: 'REF-2026-0100',
      MatterTitle: 'Export Licensing',
      ReferringProfessionalID: REFERRING_PRO_ID,
    } as ReferralRequestEntity;

    // Coordinator is the actor -> Coordinator must be excluded, Referring Pro & Admin notified
    const result = await ReferralsNotificationService.NotifyOutcomeOrFeedbackRecorded({
      kind: 'Outcome',
      recordId: '90000000-0000-4000-8000-000000000001',
      request,
      assignmentId: ASSIGN_1_ID,
      outcomeStatus: 'Resolved',
      contextUser: makeUser(COORD_USER_ID, ['Coordinator']),
      provider,
    });

    expect(result.RecipientCount).toBe(2);
    expect(result.SentCount).toBe(2);
    expect(transport.Sent.map((s) => s.userId)).toEqual([REFERRING_USER_ID, ADMIN_USER_ID]);
    for (const notice of transport.Sent) {
      expect(notice.typeNameOrId).toBe(REFERRALS_NOTIFICATION_TYPES.OUTCOME_FEEDBACK_RECORDED);
      expect(notice.priority).toBe('Low');
      expect(notice.needsAction).toBe(false);
    }
  });

  it('SubmitReferralFeedback triggers Referrals: Outcome & Feedback Recorded excluding the submitting professional', async () => {
    const transport = new RecordingTransport();
    ReferralsNotificationService.SetTransportForTesting(transport);

    const feedbackRows: ReferralFeedbackEntity[] = [];
    const proRecord = {
      ID: PRO_1_ID,
      UserID: PRO_1_USER_ID,
      PersonID: null,
      Email: 'pro1@example.com',
      AverageRating: null as number | null,
      TotalCompletedCount: 0,
    };

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          return {
            ID: ASSIGN_1_ID,
            ReferralRequestID: REQ_ID,
            ProfessionalProfileID: PRO_1_ID,
            Status: 'Completed',
            Load: async (id: string) => id.toLowerCase() === ASSIGN_1_ID.toLowerCase(),
          } as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Referral Requests') {
          return {
            ID: REQ_ID,
            RequestNumber: 'REF-FB-01',
            SeekerEmail: 'seeker@example.com',
            SeekerPersonID: null,
            ReferringProfessionalID: REFERRING_PRO_ID,
            MatterTitle: 'Dairy Dispute',
            Load: async () => true,
          } as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          const obj = {
            ...proRecord,
            Load: async (id: string) => {
              if (id.toLowerCase() === REFERRING_PRO_ID.toLowerCase()) {
                obj.ID = REFERRING_PRO_ID;
                obj.UserID = REFERRING_USER_ID;
                return true;
              }
              Object.assign(obj, proRecord);
              return id.toLowerCase() === PRO_1_ID.toLowerCase();
            },
            Save: async () => true,
          };
          return obj as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Referral Feedbacks') {
          const fb = {
            ID: '95000000-0000-4000-8000-000000000001',
            NewRecord: () => undefined,
            Save: async () => {
              feedbackRows.push(fb as object as ReferralFeedbackEntity);
              return true;
            },
          };
          return fb as object as T;
        }
        throw new Error(`Unexpected GetEntityObject('${entityName}')`);
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ_BizApps_Referrals: Referral Feedbacks') {
          return { Success: true, Results: feedbackRows as object as T[] } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          return { Success: true, Results: [{ ID: ASSIGN_1_ID, Status: 'Completed' }] as object as T[] } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ: User Roles') {
          return { Success: true, Results: [{ UserID: COORD_USER_ID, Role: 'Coordinator' }] as object as T[] } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ: Users') {
          return { Success: true, Results: [{ ID: COORD_USER_ID, IsActive: true }] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async <T>(params: RunViewParams[]) => Promise.all(params.map((p) => provider.RunView<T>(p))),
    } as object as IMetadataProvider & IRunViewProvider;

    const svc = ReferralCredentialService.Instance;
    const res = await svc.SubmitReferralFeedback(
      {
        ReferralAssignmentID: ASSIGN_1_ID,
        Rating: 5,
        OutcomeStatus: 'Resolved',
        Comments: 'Great collaboration.',
      },
      makeUser(PRO_1_USER_ID, ['Member'], 'pro1@example.com'),
      provider,
    );

    expect(res.Success).toBe(true);
    expect(transport.Sent).toHaveLength(2);
    expect(transport.Sent.map((s) => s.userId)).toEqual([REFERRING_USER_ID, COORD_USER_ID]);
    expect(transport.Sent[0].typeNameOrId).toBe(REFERRALS_NOTIFICATION_TYPES.OUTCOME_FEEDBACK_RECORDED);
  });

  it('StampNotificationsActionCompleted fails gracefully on pre-Edge-10 schema errors', async () => {
    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async () => {
        throw new Error('Should never be called');
      },
      RunView: async () => {
        throw new Error("Invalid column name 'ActionCompletedAt'");
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const count = await ReferralsNotificationService.StampNotificationsActionCompleted(
      { resourceRecordId: ASSIGN_1_ID },
      makeUser(PRO_1_USER_ID),
      provider,
    );
    expect(count).toBe(0);
  });

  it('uses resolved server system user for cross-user reads, delivery, and multi-recipient stamping when actor is non-admin', async () => {
    const SYSTEM_USER_ID = '50000000-0000-4000-8000-000000000999';
    const INACTIVE_COORD_ID = '50000000-0000-4000-8000-000000000098';
    const systemUser = makeUser(SYSTEM_USER_ID, ['Administrator'], 'system@example.com');
    const memberActor = makeUser(PRO_1_USER_ID, ['Member'], 'member@example.com');
    ReferralsNotificationService.SetSystemUserResolver(() => systemUser);

    const observedTransportUsers: string[] = [];
    const observedRunViewUsers: string[] = [];
    const observedStampFilters: string[] = [];

    class InspectingTransport extends BaseReferralsNotificationTransport {
      public override async SendNotification(_params: SendReferralsNotificationParams, ctxUser: UserInfo) {
        observedTransportUsers.push(ctxUser.ID);
        return { success: true, inAppNotificationId: 'n-sys' };
      }
    }
    ReferralsNotificationService.SetTransportForTesting(new InspectingTransport());

    const row: NotificationRowSpy = {
      ID: '80000000-0000-4000-8000-000000000055',
      ResourceRecordID: ASSIGN_1_ID,
      NotificationType: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
      ActionCompletedAt: null,
      SavedCount: 0,
    };

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async () => {
        throw new Error('Unexpected');
      },
      RunView: async <T>(params: RunViewParams, ctxUser?: UserInfo) => {
        if (ctxUser?.ID) observedRunViewUsers.push(ctxUser.ID);
        if (params.EntityName === 'MJ: User Roles') {
          return {
            Success: true,
            Results: [
              { UserID: COORD_USER_ID, Role: 'Coordinator' },
              { UserID: INACTIVE_COORD_ID, Role: 'Coordinator' },
              { UserID: ADMIN_USER_ID, Role: 'Owner' }, // excluded super-admin role
            ] as object as T[],
          } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ: Users') {
          // Verify no SQL-Server-only IsActive = 1 predicate in ExtraFilter (PostgreSQL dual-dialect safe)
          expect(params.ExtraFilter).not.toContain('IsActive = 1');
          return {
            Success: true,
            Results: [
              { ID: COORD_USER_ID, IsActive: true },
              { ID: INACTIVE_COORD_ID, IsActive: false },
            ] as object as T[],
          } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ: User Notifications') {
          observedStampFilters.push(params.ExtraFilter ?? '');
          return { Success: true, Results: [makeMockNotificationEntity(row)] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const coords = await ReferralsNotificationService.ResolveCoordinatorAndAdminUserIds(memberActor, provider);
    expect(coords).toEqual([COORD_USER_ID]);
    expect(observedRunViewUsers.every((uid) => uid === SYSTEM_USER_ID)).toBe(true);

    await ReferralsNotificationService.NotifyOutcomeOrFeedbackRecorded({
      kind: 'Outcome',
      recordId: '90000000-0000-4000-8000-000000000088',
      request: { ID: REQ_ID, RequestNumber: 'REF-SYS-1', MatterTitle: 'Sys Test' } as ReferralRequestEntity,
      outcomeStatus: 'Resolved',
      contextUser: memberActor,
      provider,
    });
    expect(observedTransportUsers).toEqual([SYSTEM_USER_ID]);

    const stamped = await ReferralsNotificationService.StampNotificationsActionCompleted(
      {
        resourceRecordId: ASSIGN_1_ID,
        notificationTypeId: REFERRALS_NOTIFICATION_TYPE_IDS.ASSIGNMENT_OFFERED,
      },
      memberActor,
      provider,
    );
    expect(stamped).toBe(1);
    expect(observedStampFilters[0]).toContain(`NotificationTypeID = '${REFERRALS_NOTIFICATION_TYPE_IDS.ASSIGNMENT_OFFERED}'`);
    expect(observedRunViewUsers.every((uid) => uid === SYSTEM_USER_ID)).toBe(true);
  });

  it('RespondToAssignment self-heals lingering open offer notifications when assignment is already terminal', async () => {
    const row: NotificationRowSpy = {
      ID: '80000000-0000-4000-8000-000000000066',
      ResourceRecordID: ASSIGN_1_ID,
      NotificationType: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
      ActionCompletedAt: null,
      SavedCount: 0,
    };

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          return {
            ID: ASSIGN_1_ID,
            ReferralRequestID: REQ_ID,
            ProfessionalProfileID: PRO_1_ID,
            Status: 'Expired',
            Load: async () => true,
          } as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return {
            ID: PRO_1_ID,
            UserID: PRO_1_USER_ID,
            Load: async () => true,
          } as object as T;
        }
        throw new Error(`Unexpected '${entityName}'`);
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ: User Notifications') {
          return { Success: true, Results: [makeMockNotificationEntity(row)] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    await expect(
      CascadeRoutingService.RespondToAssignment(
        { ReferralAssignmentID: ASSIGN_1_ID, Action: 'Accept', ConflictCheckAttested: true },
        makeUser(PRO_1_USER_ID),
        provider,
      ),
    ).rejects.toThrow(ConcurrencyConflictError);
    expect(row.ActionCompletedAt).toBeInstanceOf(Date);
    expect(row.SavedCount).toBe(1);
  });

  it('ParseReferralAssignmentPayload handles plain objects, JSON strings, and double-encoded JSON strings defensively', () => {
    const obj = { assignmentId: ASSIGN_1_ID, referralId: REQ_ID, practiceArea: 'Tax' };
    expect(ParseReferralAssignmentPayload(obj)?.practiceArea).toBe('Tax');
    expect(ParseReferralAssignmentPayload(JSON.stringify(obj))?.practiceArea).toBe('Tax');
    expect(ParseReferralAssignmentPayload(JSON.stringify(JSON.stringify(obj)))?.practiceArea).toBe('Tax');
  });
});

describe('ReferralAssignmentCardDriver (L0 BaseNotificationCardDriver contract)', () => {
  const driver = new ReferralAssignmentCardDriver();

  function makeNotification(overrides: Partial<NotificationFeedRecord> = {}): NotificationFeedRecord {
    return {
      ID: 'aa000000-0000-4000-8000-000000000001',
      UserID: PRO_1_USER_ID,
      Title: '[REF-2026-0042] Cross-Border Export Review',
      Message: 'Review conflict check parties and accept or decline.',
      Unread: true,
      CardDriverClass: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
      NotificationType: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
      Priority: 'High',
      NeedsAction: true,
      ActionCompletedAt: null,
      ResourceRecordID: ASSIGN_1_ID,
      ResourceConfiguration: JSON.stringify({
        cardDriver: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
        assignmentId: ASSIGN_1_ID,
        referralId: REQ_ID,
        requestNumber: 'REF-2026-0042',
        referralSummary: 'Need regulatory representation for EU export inspection.',
        practiceArea: 'Regulatory Law',
        jurisdiction: 'New York',
        urgencyLevel: 'Urgent',
        conflictStatus: 'Cleared',
        conflictParties: [{ partyName: 'Acme Rival Corp', partyRole: 'Adverse', organizationName: 'Acme Holdings' }],
        clientInfo: { clientName: 'Jane Seeker', companyName: 'Fromage Labs', contactRedactedUntilAccepted: true },
        expiresAt: new Date(Date.now() + 4 * 60 * 60 * 1000).toISOString(),
        matchScore: 93,
      }),
      ...overrides,
    };
  }

  it('CanRender matches by CardDriverClass, NotificationType, or ResourceConfiguration.cardDriver', () => {
    expect(driver.DriverKey).toBe('ReferralAssignmentCard');
    expect(driver.CanRender(makeNotification())).toBe(true);
    expect(driver.CanRender(makeNotification({ CardDriverClass: null }))).toBe(true);
    expect(driver.CanRender(makeNotification({ CardDriverClass: null, NotificationType: null }))).toBe(true);
    expect(
      driver.CanRender(
        makeNotification({
          CardDriverClass: 'OtherCard',
          NotificationType: 'Referrals: SLA Escalation',
          ResourceConfiguration: '{}',
        }),
      ),
    ).toBe(false);
  });

  it('BuildCardModel produces full active card model with conflict parties, badges, and Accept/Decline actions', () => {
    const model = driver.BuildCardModel(makeNotification());
    expect(model.DriverKey).toBe('ReferralAssignmentCard');
    expect(model.Icon).toBe('fa-user-tie');
    expect(model.Color).toBe('#0076B6');
    expect(model.IsResolved).toBe(false);
    expect(model.Actions.map((a) => a.Key)).toEqual(['accept', 'decline', 'open-target']);
    expect(model.Actions[0].RequiresConfirmation).toBe(true);
    expect(model.MetadataRows.some((r) => r.Label === 'Conflict Parties' && r.Value.includes('Acme Rival Corp'))).toBe(true);
    expect(model.MetadataRows.some((r) => r.Label === 'Client (Conflict Check)' && r.Value.includes('Jane Seeker'))).toBe(true);
    expect(model.NavigationIntent?.EntityName).toBe('MJ_BizApps_Referrals: Referral Assignments');
    expect(model.NavigationIntent?.RecordID).toBe(ASSIGN_1_ID);
  });

  it('BuildCardModel disables Accept/Decline and renders ResolvedBanner when ActionCompletedAt is set or SLA expired', () => {
    const resolvedModel = driver.BuildCardModel(
      makeNotification({ ActionCompletedAt: '2026-12-01T12:00:00.000Z' }),
    );
    expect(resolvedModel.IsResolved).toBe(true);
    expect(resolvedModel.Actions.map((a) => a.Key)).toEqual(['open-target']);
    expect(resolvedModel.ResolvedBanner?.Tone).toBe('success');

    const expiredModel = driver.BuildCardModel(
      makeNotification({
        ResourceConfiguration: JSON.stringify({
          assignmentId: ASSIGN_1_ID,
          referralId: REQ_ID,
          expiresAt: new Date(Date.now() - 60_000).toISOString(),
        }),
      }),
    );
    expect(expiredModel.IsResolved).toBe(true);
    expect(expiredModel.Actions.map((a) => a.Key)).toEqual(['open-target']);
    expect(expiredModel.ResolvedBanner?.Tone).toBe('warning');
  });

  it('ResolveAction enforces conflict-check attestation on accept, supports decline/conflict, open-target, mark-done, mark-read', () => {
    const notification = makeNotification();

    // Missing conflict attestation -> blocked with RequiresInput
    const unattested = driver.ResolveAction('accept', notification, {});
    expect(unattested.Handled).toBe(false);
    expect(unattested.RequiresInput).toBe(true);
    expect(unattested.ValidationError).toContain('Conflict-check attestation');

    // Attested accept -> produces Referrals.RespondToReferral input
    const accepted = driver.ResolveAction('accept', notification, { conflictCheckAttested: true });
    expect(accepted.Handled).toBe(true);
    expect(accepted.OperationKey).toBe('Referrals.RespondToReferral');
    expect(accepted.OperationInput).toMatchObject({
      ReferralAssignmentID: ASSIGN_1_ID,
      Action: 'Accept',
      ConflictCheckAttested: true,
    });
    expect(accepted.MarkDone).toBe(true);

    // Decline with custom reason
    const declined = driver.ResolveAction('decline', notification, { declineReason: 'Schedule conflict' });
    expect(declined.Handled).toBe(true);
    expect(declined.OperationInput).toMatchObject({
      ReferralAssignmentID: ASSIGN_1_ID,
      Action: 'Decline',
      DeclineReason: 'Schedule conflict',
    });

    // Decline flagged as conflict of interest
    const conflictDeclined = driver.ResolveAction('decline', notification, {
      isConflict: true,
      reason: 'Represent adverse party',
    });
    expect(conflictDeclined.Handled).toBe(true);
    expect(conflictDeclined.OperationInput).toMatchObject({
      ReferralAssignmentID: ASSIGN_1_ID,
      Action: 'ConflictReject',
      DeclineReason: 'Represent adverse party',
    });

    // Already-resolved notification rejects accept/decline
    const alreadyDone = driver.ResolveAction(
      'accept',
      makeNotification({ ActionCompletedAt: '2026-12-01T12:00:00.000Z' }),
      { conflictCheckAttested: true },
    );
    expect(alreadyDone.Handled).toBe(false);
    expect(alreadyDone.ValidationError).toContain('already been resolved');

    // Utility actions
    expect(driver.ResolveAction('open-target', notification).NavigationIntent?.RecordID).toBe(ASSIGN_1_ID);
    expect(driver.ResolveAction('mark-done', notification).MarkDone).toBe(true);
    expect(driver.ResolveAction('mark-read', notification).MarkRead).toBe(true);
    expect(driver.ResolveAction('unsupported-action', notification).Handled).toBe(false);
  });

  it('RegisterReferralAssignmentCardDriver registers the driver into a compatible registry', () => {
    const registered: BaseNotificationCardDriverLike[] = [];
    RegisterReferralAssignmentCardDriver({
      Register(d) {
        registered.push(d);
      },
    });
    expect(registered).toHaveLength(1);
    expect(registered[0].DriverKey).toBe('ReferralAssignmentCard');
  });
});

describe('Wave 4B Metadata & Zero Direct-Write Guards', () => {
  const repoRoot = resolve(process.cwd(), '../..');

  it('ships all 3 MJ: User Notification Types with exact Edge 10 Unified Inbox fields', () => {
    const raw = readFileSync(
      join(repoRoot, 'metadata/notification-types/.referrals-notification-types.json'),
      'utf8',
    );
    const records = JSON.parse(raw) as Array<{
      fields: Record<string, string | number | boolean | null>;
      primaryKey: { ID: string };
    }>;

    expect(records).toHaveLength(3);

    const byName = new Map(records.map((r) => [String(r.fields['Name']), r.fields]));

    expect(byName.get('Referrals: Assignment Offered')).toMatchObject({
      DefaultPriority: 'High',
      Priority: 5,
      DefaultNeedsAction: true,
      DefaultInApp: true,
      DefaultEmail: true,
      DefaultSMS: false,
      Icon: 'fa-user-tie',
      Color: '#0076B6',
      CardDriverClass: 'ReferralAssignmentCard',
      WrapInBrandKit: true,
    });

    expect(byName.get('Referrals: SLA Escalation')).toMatchObject({
      DefaultPriority: 'High',
      Priority: 5,
      DefaultNeedsAction: true,
      DefaultInApp: true,
      DefaultEmail: true,
      DefaultSMS: false,
      Icon: 'fa-triangle-exclamation',
      Color: '#C62828',
      WrapInBrandKit: true,
    });

    expect(byName.get('Referrals: Outcome & Feedback Recorded')).toMatchObject({
      DefaultPriority: 'Low',
      Priority: 20,
      DefaultNeedsAction: false,
      DefaultInApp: true,
      DefaultEmail: false,
      DefaultSMS: false,
      Icon: 'fa-star',
      Color: '#2E7D32',
      WrapInBrandKit: true,
    });
  });

  it('contains ZERO direct writes to MJ: User Notifications across all production source files', () => {
    const pkgDirs = [
      'packages/Core/src',
      'packages/Actions/src',
      'packages/Angular/src',
      'packages/EntitiesServer/src',
      'packages/Server/src',
    ];
    const forbidden = /(?:GetEntityObject|NewEntity)\s*(?:<[^>]+>)?\s*\(\s*['"]MJ: User Notifications['"]/;
    for (const rel of pkgDirs) {
      for (const file of collectTsFiles(join(repoRoot, rel))) {
        const content = readFileSync(file, 'utf8');
        expect(content, `Direct write to MJ: User Notifications found in ${file}`).not.toMatch(forbidden);
      }
    }
  });
});
