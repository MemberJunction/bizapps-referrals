import '@angular/compiler';
import { SimpleChange } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import {
  BrowserDynamicTestingModule,
  platformBrowserDynamicTesting,
} from '@angular/platform-browser-dynamic/testing';
import { JSDOM } from 'jsdom';
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { MJGlobal } from '@memberjunction/global';
import {
  NotificationFeedRecord,
  NotificationNavigationIntent,
  REFERRALS_NOTIFICATION_TYPES,
  REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
  RespondToReferralInput,
  ResponseOutcome,
} from '@mj-biz-apps/referrals-core';
import {
  NotificationReadChangeEvent,
  ReferralAssignmentCardComponent,
  ReferralsNotificationCardBase,
  RegisterReferralAssignmentNotificationCard,
} from '../lib/notifications/referral-assignment-card.component.js';

const dom = new JSDOM('<!doctype html><html><body></body></html>');
Object.assign(globalThis, {
  window: dom.window,
  document: dom.window.document,
  HTMLElement: dom.window.HTMLElement,
  Node: dom.window.Node,
  Event: dom.window.Event,
  CustomEvent: dom.window.CustomEvent,
});

const ASSIGN_ID = '30000000-0000-4000-8000-000000000001';
const REQ_ID = '20000000-0000-4000-8000-000000000001';
const USER_ID = '50000000-0000-4000-8000-000000000001';

function makeNotification(overrides: Partial<NotificationFeedRecord> = {}): NotificationFeedRecord {
  return {
    ID: 'aa000000-0000-4000-8000-000000000001',
    UserID: USER_ID,
    Title: '[REF-2026-0042] Export Compliance Matter',
    Message: 'Review conflict check parties and accept or decline.',
    Unread: true,
    CardDriverClass: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
    NotificationType: REFERRALS_NOTIFICATION_TYPES.ASSIGNMENT_OFFERED,
    Priority: 'High',
    NeedsAction: true,
    ActionCompletedAt: null,
    ResourceRecordID: ASSIGN_ID,
    ResourceConfiguration: JSON.stringify({
      cardDriver: REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
      assignmentId: ASSIGN_ID,
      referralId: REQ_ID,
      requestNumber: 'REF-2026-0042',
      referralSummary: 'Need regulatory representation for EU export inspection.',
      practiceArea: 'Regulatory Law',
      jurisdiction: 'New York',
      urgencyLevel: 'Urgent',
      conflictStatus: 'Cleared',
      conflictParties: [{ partyName: 'Acme Rival Corp', partyRole: 'Adverse' }],
      clientInfo: { clientName: 'Jane Seeker', companyName: 'Fromage Labs', contactRedactedUntilAccepted: true },
      expiresAt: new Date(Date.now() + 6 * 60 * 60 * 1000).toISOString(),
      matchScore: 95,
    }),
    ...overrides,
  };
}

describe('ReferralAssignmentCardComponent (Angular Custom Card)', () => {
  beforeAll(() => {
    try {
      TestBed.initTestEnvironment(BrowserDynamicTestingModule, platformBrowserDynamicTesting());
    } catch {
      // Already initialized by another test file in the same process
    }
  });

  beforeEach(async () => {
    TestBed.resetTestingModule();
    await TestBed.configureTestingModule({
      imports: [ReferralAssignmentCardComponent],
    }).compileComponents();
  });

  afterEach(() => {
    TestBed.resetTestingModule();
  });

  it('requires conflict-check attestation before Accept and emits ActionCompleted on server success', async () => {
    const fixture = TestBed.createComponent(ReferralAssignmentCardComponent);
    const comp = fixture.componentInstance;
    const notif = makeNotification();

    const executorCalls: RespondToReferralInput[] = [];
    comp.ExecuteResponse = vi.fn(async (input: RespondToReferralInput): Promise<ResponseOutcome> => {
      executorCalls.push(input);
      return {
        ReferralAssignmentID: input.ReferralAssignmentID,
        ReferralRequestID: REQ_ID,
        AssignmentStatus: 'Accepted',
        RequestStatus: 'Accepted',
        NextOfferedAssignmentID: null,
        NextOfferedProfessionalID: null,
      };
    });

    const completedEvents: Array<{ NotificationID: string; ActionKey?: string; Outcome?: string }> = [];
    const readEvents: NotificationReadChangeEvent[] = [];
    const doneEvents: Array<{ NotificationID: string }> = [];
    comp.ActionCompleted.subscribe((e) => completedEvents.push(e));
    comp.MarkReadChange.subscribe((e) => readEvents.push(e));
    comp.MarkDone.subscribe((e) => doneEvents.push(e));

    comp.Notification = notif;
    comp.ngOnChanges({ Notification: new SimpleChange(undefined, notif, true) });
    fixture.detectChanges();

    // Without attestation: OnAccept blocks with validation error and does not call server
    await comp.OnAccept();
    expect(executorCalls).toHaveLength(0);
    expect(comp.ErrorMessage).toContain('Conflict-check attestation');

    // Attest and accept
    comp.ConflictCheckAttested = true;
    await comp.OnAccept();

    expect(executorCalls).toHaveLength(1);
    expect(executorCalls[0]).toMatchObject({
      ReferralAssignmentID: ASSIGN_ID,
      Action: 'Accept',
      ConflictCheckAttested: true,
    });
    expect(comp.IsResolved).toBe(true);
    expect(comp.IsDisabled).toBe(true);
    expect(comp.EffectiveResolvedBanner?.Label).toContain('accepted');
    expect(readEvents).toEqual([{ NotificationID: notif.ID, Unread: false }]);
    expect(doneEvents).toEqual([{ NotificationID: notif.ID }]);
    expect(completedEvents).toEqual([
      { NotificationID: notif.ID, ActionKey: 'accept', Outcome: 'Accepted' },
    ]);
  });

  it('supports inline Decline with optional reason and ConflictReject toggle', async () => {
    const fixture = TestBed.createComponent(ReferralAssignmentCardComponent);
    const comp = fixture.componentInstance;
    const notif = makeNotification();

    const executorCalls: RespondToReferralInput[] = [];
    comp.ExecuteResponse = vi.fn(async (input: RespondToReferralInput): Promise<ResponseOutcome> => {
      executorCalls.push(input);
      return {
        ReferralAssignmentID: input.ReferralAssignmentID,
        ReferralRequestID: REQ_ID,
        AssignmentStatus: input.Action === 'ConflictReject' ? 'ConflictRejected' : 'Declined',
        RequestStatus: 'Routed',
        NextOfferedAssignmentID: '30000000-0000-4000-8000-000000000002',
        NextOfferedProfessionalID: '40000000-0000-4000-8000-000000000002',
      };
    });

    const completedEvents: Array<{ NotificationID: string; ActionKey?: string; Outcome?: string }> = [];
    comp.ActionCompleted.subscribe((e) => completedEvents.push(e));

    comp.Notification = notif;
    comp.ngOnChanges({ Notification: new SimpleChange(undefined, notif, true) });

    comp.OnOpenDecline();
    expect(comp.ShowDeclineForm).toBe(true);

    comp.DeclineReason = 'Opposing counsel conflict';
    comp.FlagAsConflict = true;
    await comp.OnConfirmDecline();

    expect(executorCalls).toHaveLength(1);
    expect(executorCalls[0]).toMatchObject({
      ReferralAssignmentID: ASSIGN_ID,
      Action: 'ConflictReject',
      DeclineReason: 'Opposing counsel conflict',
    });
    expect(comp.IsResolved).toBe(true);
    expect(comp.ShowDeclineForm).toBe(false);
    expect(completedEvents).toEqual([
      { NotificationID: notif.ID, ActionKey: 'decline', Outcome: 'ConflictRejected' },
    ]);
  });

  it('displays safe domain errors and sanitizes unexpected technical errors without resolving the card', async () => {
    const fixture = TestBed.createComponent(ReferralAssignmentCardComponent);
    const comp = fixture.componentInstance;
    const notif = makeNotification();

    comp.ExecuteResponse = vi.fn(async () => {
      throw new Error('Assignment SLA deadline has expired.');
    });

    comp.Notification = notif;
    comp.ngOnChanges({ Notification: new SimpleChange(undefined, notif, true) });
    comp.ConflictCheckAttested = true;

    await comp.OnAccept();

    expect(comp.ErrorMessage).toBe('Assignment SLA deadline has expired.');
    expect(comp.IsResolved).toBe(false);
    expect(comp.IsSubmitting).toBe(false);

    // Unexpected low-level SQL/constraint error (even containing the word "conflicted") must be sanitized
    comp.ExecuteResponse = vi.fn(async () => {
      throw new Error('The UPDATE statement conflicted with the FOREIGN KEY constraint FK_ReferralAssignment: ECONNREFUSED');
    });
    await comp.OnAccept();
    expect(comp.ErrorMessage).not.toContain('FOREIGN KEY');
    expect(comp.ErrorMessage).not.toContain('ECONNREFUSED');
    expect(comp.ErrorMessage).toContain('Unable to record your referral response');
  });

  it('disables inline actions when Notification.ActionCompletedAt or ResolvedBanner is set and emits Navigate/MarkRead/MarkDone', () => {
    const fixture = TestBed.createComponent(ReferralAssignmentCardComponent);
    const comp = fixture.componentInstance;
    const activeNotif = makeNotification();
    comp.Notification = activeNotif;
    comp.ngOnChanges({ Notification: new SimpleChange(undefined, activeNotif, true) });

    const navEvents: NotificationNavigationIntent[] = [];
    const readEvents: NotificationReadChangeEvent[] = [];
    const doneEvents: Array<{ NotificationID: string }> = [];
    comp.Navigate.subscribe((e) => navEvents.push(e));
    comp.MarkReadChange.subscribe((e) => readEvents.push(e));
    comp.MarkDone.subscribe((e) => doneEvents.push(e));

    comp.OnOpenTarget();
    comp.OnToggleRead();
    comp.OnMarkDone();

    expect(navEvents).toHaveLength(1);
    expect(readEvents).toEqual([{ NotificationID: activeNotif.ID, Unread: false }]);
    expect(doneEvents).toEqual([{ NotificationID: activeNotif.ID }]);

    const resolvedNotif = makeNotification({ ActionCompletedAt: '2026-12-10T10:00:00.000Z' });
    comp.Notification = resolvedNotif;
    comp.ngOnChanges({ Notification: new SimpleChange(activeNotif, resolvedNotif, false) });
    expect(comp.IsResolved).toBe(true);
    expect(comp.IsDisabled).toBe(true);
  });

  it('RegisterReferralAssignmentNotificationCard registers ReferralAssignmentCardComponent in ClassFactory', () => {
    RegisterReferralAssignmentNotificationCard();
    const regs = MJGlobal.Instance.ClassFactory.GetAllRegistrations(
      ReferralsNotificationCardBase,
      REFERRAL_ASSIGNMENT_CARD_DRIVER_KEY,
    );
    expect(regs.length).toBeGreaterThan(0);
    expect(regs.some((r) => r.SubClass === ReferralAssignmentCardComponent)).toBe(true);
  });
});
