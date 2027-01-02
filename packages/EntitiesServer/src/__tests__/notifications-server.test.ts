import { afterEach, describe, expect, it, vi } from 'vitest';
import { BaseEntity, IMetadataProvider, IRunViewProvider, RunViewParams, RunViewResult, UserInfo } from '@memberjunction/core';
import {
  BaseReferralsNotificationTransport,
  REFERRALS_NOTIFICATION_TYPES,
  ReferralsNotificationService,
  SendReferralsNotificationParams,
} from '@mj-biz-apps/referrals-core';

const configMock = vi.fn(async () => undefined);
const sendNotificationMock = vi.fn(async () => ({
  success: true,
  inAppNotificationId: 'notif-server-1',
  deliveryChannels: { inApp: true, email: true, sms: false },
}));

vi.mock('@memberjunction/notifications', () => ({
  NotificationEngine: {
    get Instance() {
      return {
        Config: configMock,
        SendNotification: sendNotificationMock,
      };
    },
  },
}));

import {
  NotificationEngineReferralsTransport,
  ReferralAssignmentServerEntity,
  ReferralEscalationServerEntity,
  ReferralFeedbackServerEntity,
  ReferralOutcomeServerEntity,
} from '../index.js';

const USER_PRO = '50000000-0000-4000-8000-000000000001';
const USER_COORD = '50000000-0000-4000-8000-000000000010';
const USER_REFERRING = '50000000-0000-4000-8000-000000000020';
const REQ_ID = '20000000-0000-4000-8000-000000000001';
const ASSIGN_ID = '30000000-0000-4000-8000-000000000001';
const ESC_ID = '70000000-0000-4000-8000-000000000001';
const PRO_ID = '40000000-0000-4000-8000-000000000001';
const REF_PRO_ID = '40000000-0000-4000-8000-000000000009';

function makeUser(id: string): UserInfo {
  return new UserInfo(undefined, { ID: id, Name: 'Server Test User' });
}

describe('EntitiesServer Notification Transport & Entity Hooks', () => {
  afterEach(() => {
    ReferralsNotificationService.SetTransportForTesting(null);
    configMock.mockClear();
    sendNotificationMock.mockClear();
  });

  it('NotificationEngineReferralsTransport configures and delegates to NotificationEngine.Instance.SendNotification', async () => {
    const transport = new NotificationEngineReferralsTransport();
    const user = makeUser(USER_COORD);
    const result = await transport.SendNotification(
      {
        userId: USER_PRO,
        typeNameOrId: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
        title: 'Offer',
        message: 'Details',
        priority: 'High',
        needsAction: true,
        resourceRecordId: ASSIGN_ID,
      },
      user,
    );

    expect(configMock).toHaveBeenCalledWith(false, user);
    expect(sendNotificationMock).toHaveBeenCalledTimes(1);
    expect(result.success).toBe(true);
    expect(result.inAppNotificationId).toBe('notif-server-1');
  });

  it('ReferralAssignmentServerEntity emits Assignment Offered on direct offer save and stamps ActionCompletedAt on transition out of Offered', async () => {
    const sent: SendReferralsNotificationParams[] = [];
    class MockTransport extends BaseReferralsNotificationTransport {
      public override async SendNotification(params: SendReferralsNotificationParams) {
        sent.push(params);
        return { success: true, inAppNotificationId: 'n1' };
      }
    }
    ReferralsNotificationService.SetTransportForTesting(new MockTransport());

    let stamped = false;
    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Referral Requests') {
          return {
            ID: REQ_ID,
            RequestNumber: 'REF-DIRECT-1',
            SeekerName: 'Direct Client',
            MatterTitle: 'Direct Assignment Matter',
            MatterSummary: 'Direct summary',
            UrgencyLevel: 'Standard',
            RequiresProBono: false,
            Load: async () => true,
          } as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return {
            ID: PRO_ID,
            UserID: USER_PRO,
            Load: async () => true,
          } as object as T;
        }
        throw new Error(`Unexpected entity '${entityName}'`);
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ: User Notifications') {
          const row = {
            Get: () => REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
            Set: (field: string) => {
              if (field === 'ActionCompletedAt') stamped = true;
            },
            Save: async () => true,
          } as object as BaseEntity;
          return { Success: true, Results: [row] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const saveSpy = vi.spyOn(BaseEntity.prototype, 'Save').mockResolvedValue(true);
    try {
      const entity = Object.create(ReferralAssignmentServerEntity.prototype) as ReferralAssignmentServerEntity & {
        ID: string;
        ReferralRequestID: string;
        ProfessionalProfileID: string;
        Status: string;
        IsSaved: boolean;
        Fields: Array<{ Name: string; OldValue: string | null }>;
        ContextCurrentUser: UserInfo;
        ProviderToUse: IMetadataProvider & IRunViewProvider;
      };
      Object.defineProperties(entity, {
        ID: { value: ASSIGN_ID, writable: true, configurable: true },
        ReferralRequestID: { value: REQ_ID, writable: true, configurable: true },
        ProfessionalProfileID: { value: PRO_ID, writable: true, configurable: true },
        Status: { value: 'Offered', writable: true, configurable: true },
        ConflictStatus: { value: 'Cleared', writable: true, configurable: true },
        CascadeOrder: { value: 1, writable: true, configurable: true },
        MatchScore: { value: 88, writable: true, configurable: true },
        SLADeadlineAt: { value: new Date(Date.now() + 8 * 60 * 60 * 1000), writable: true, configurable: true },
        IsSaved: { value: false, writable: true, configurable: true },
        Fields: { value: [{ Name: 'Status', OldValue: 'Queued' }], writable: true, configurable: true },
        ContextCurrentUser: { value: makeUser(USER_COORD), writable: true, configurable: true },
        ProviderToUse: { value: provider, writable: true, configurable: true },
      });

      // 1. Direct save as Offered emits Referrals: Assignment Offered
      expect(await entity.Save()).toBe(true);
      expect(sent).toHaveLength(1);
      expect(sent[0].typeNameOrId).toBe(REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED);
      expect(sent[0].userId).toBe(USER_PRO);

      // 2. Managed scope suppresses duplicate notification emission
      sent.length = 0;
      await ReferralsNotificationService.WithManagedScope('assignment', REQ_ID, async () => {
        expect(await entity.Save()).toBe(true);
      });
      expect(sent).toHaveLength(0);

      // 3. Direct transition Offered -> Withdrawn (reassigned) stamps ActionCompletedAt
      entity.IsSaved = true;
      entity.Fields = [{ Name: 'Status', OldValue: 'Offered' }];
      entity.Status = 'Withdrawn';
      expect(await entity.Save()).toBe(true);
      expect(stamped).toBe(true);
    } finally {
      saveSpy.mockRestore();
    }
  });

  it('ReferralEscalationServerEntity stamps ActionCompletedAt on direct Resolved save', async () => {
    let stamped = false;
    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async () => {
        throw new Error('Unexpected GetEntityObject');
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ: User Notifications') {
          const row = {
            Get: () => REFERRALS_NOTIFICATION_TYPES.SLA_ESCALATION,
            Set: (field: string) => {
              if (field === 'ActionCompletedAt') stamped = true;
            },
            Save: async () => true,
          } as object as BaseEntity;
          return { Success: true, Results: [row] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const saveSpy = vi.spyOn(BaseEntity.prototype, 'Save').mockResolvedValue(true);
    try {
      const entity = Object.create(ReferralEscalationServerEntity.prototype) as ReferralEscalationServerEntity & {
        ID: string;
        Status: string;
        IsSaved: boolean;
        Fields: Array<{ Name: string; OldValue: string | null }>;
        ContextCurrentUser: UserInfo;
        ProviderToUse: IMetadataProvider & IRunViewProvider;
      };
      Object.defineProperties(entity, {
        ID: { value: ESC_ID, writable: true, configurable: true },
        Status: { value: 'Resolved', writable: true, configurable: true },
        IsSaved: { value: true, writable: true, configurable: true },
        Fields: { value: [{ Name: 'Status', OldValue: 'Open' }], writable: true, configurable: true },
        ContextCurrentUser: { value: makeUser(USER_COORD), writable: true, configurable: true },
        ProviderToUse: { value: provider, writable: true, configurable: true },
      });

      expect(await entity.Save()).toBe(true);
      expect(stamped).toBe(true);
    } finally {
      saveSpy.mockRestore();
    }
  });

  it('ReferralOutcomeServerEntity and ReferralFeedbackServerEntity emit Outcome & Feedback Recorded on direct save', async () => {
    const sent: SendReferralsNotificationParams[] = [];
    class MockTransport extends BaseReferralsNotificationTransport {
      public override async SendNotification(params: SendReferralsNotificationParams) {
        sent.push(params);
        return { success: true, inAppNotificationId: `n-${sent.length}` };
      }
    }
    ReferralsNotificationService.SetTransportForTesting(new MockTransport());

    const provider: IMetadataProvider & IRunViewProvider = {
      Entities: [],
      GetEntityObject: async <T>(entityName: string) => {
        if (entityName === 'MJ_BizApps_Referrals: Referral Requests') {
          return {
            ID: REQ_ID,
            RequestNumber: 'REF-OUT-1',
            MatterTitle: 'Export Audit',
            ReferringProfessionalID: REF_PRO_ID,
            Load: async () => true,
          } as object as T;
        }
        if (entityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return {
            ID: REF_PRO_ID,
            UserID: USER_REFERRING,
            Load: async () => true,
          } as object as T;
        }
        throw new Error(`Unexpected '${entityName}'`);
      },
      RunView: async <T>(params: RunViewParams) => {
        if (params.EntityName === 'MJ: User Roles') {
          return { Success: true, Results: [{ UserID: USER_COORD, Role: 'Coordinator' }] as object as T[] } as RunViewResult<T>;
        }
        if (params.EntityName === 'MJ: Users') {
          return { Success: true, Results: [{ ID: USER_COORD, IsActive: true }] as object as T[] } as RunViewResult<T>;
        }
        return { Success: true, Results: [] as T[] } as RunViewResult<T>;
      },
      RunViews: async () => [],
    } as object as IMetadataProvider & IRunViewProvider;

    const saveSpy = vi.spyOn(BaseEntity.prototype, 'Save').mockResolvedValue(true);
    try {
      const outcome = Object.create(ReferralOutcomeServerEntity.prototype) as ReferralOutcomeServerEntity;
      Object.defineProperties(outcome, {
        ID: { value: '91000000-0000-4000-8000-000000000001', writable: true, configurable: true },
        ReferralRequestID: { value: REQ_ID, writable: true, configurable: true },
        ReferralAssignmentID: { value: ASSIGN_ID, writable: true, configurable: true },
        OutcomeStatus: { value: 'Resolved', writable: true, configurable: true },
        IsSaved: { value: false, writable: true, configurable: true },
        ContextCurrentUser: { value: makeUser(USER_PRO), writable: true, configurable: true },
        ProviderToUse: { value: provider, writable: true, configurable: true },
      });

      expect(await outcome.Save()).toBe(true);
      expect(sent).toHaveLength(2);
      expect(sent.map((s) => s.userId)).toEqual([USER_REFERRING, USER_COORD]);

      sent.length = 0;
      const feedback = Object.create(ReferralFeedbackServerEntity.prototype) as ReferralFeedbackServerEntity;
      Object.defineProperties(feedback, {
        ID: { value: '92000000-0000-4000-8000-000000000001', writable: true, configurable: true },
        ReferralRequestID: { value: REQ_ID, writable: true, configurable: true },
        ReferralAssignmentID: { value: ASSIGN_ID, writable: true, configurable: true },
        OutcomeStatus: { value: 'Engaged', writable: true, configurable: true },
        Rating: { value: 5, writable: true, configurable: true },
        SubmittedByType: { value: 'Seeker', writable: true, configurable: true },
        IsSaved: { value: false, writable: true, configurable: true },
        ContextCurrentUser: { value: makeUser(USER_PRO), writable: true, configurable: true },
        ProviderToUse: { value: provider, writable: true, configurable: true },
      });

      expect(await feedback.Save()).toBe(true);
      expect(sent).toHaveLength(2);
      expect(sent[0].typeNameOrId).toBe(REFERRALS_NOTIFICATION_TYPES.OUTCOME_FEEDBACK_RECORDED);

      // Updating an existing feedback record must NOT re-broadcast notifications
      sent.length = 0;
      Object.defineProperty(feedback, 'IsSaved', { value: true, writable: true, configurable: true });
      expect(await feedback.Save()).toBe(true);
      expect(sent).toHaveLength(0);
    } finally {
      saveSpy.mockRestore();
    }
  });
});
