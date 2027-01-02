import '@angular/compiler';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { TestBed } from '@angular/core/testing';
import {
  BrowserDynamicTestingModule,
  platformBrowserDynamicTesting,
} from '@angular/platform-browser-dynamic/testing';
import type { IMetadataProvider, IRunViewProvider, RunViewParams, RunViewResult } from '@memberjunction/core';
import { MJGlobal } from '@memberjunction/global';
import { BaseDashboardPart, DiscoverCompiledWidgets } from '@memberjunction/ng-dashboard-viewer';
import type {
  JurisdictionEntity,
  PracticeAreaEntity,
  ProfessionalCredentialEntity,
  ProfessionalJurisdictionEntity,
  ProfessionalPracticeAreaEntity,
  ProfessionalProfileEntity,
  ReciprocitySnapshotEntity,
  ReferralAssignmentEntity,
  ReferralEscalationEntity,
  ReferralFeedbackEntity,
  ReferralRequestEntity,
} from '@mj-biz-apps/referrals-entities';
import { JSDOM } from 'jsdom';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import {
  ANALYTICS_SNAPSHOT_WIDGET_KEY,
  CREDENTIAL_VERIFICATION_QUEUE_WIDGET_KEY,
  ComputeAnalyticsSnapshot,
  ComputeOpsKpis,
  ComputeReciprocityRows,
  ComputeSupplyDemandGaps,
  ESCALATION_QUEUE_WIDGET_KEY,
  FormatEscalationCountdown,
  FormatQuarterLabel,
  FormatSlaCountdown,
  IsSlaUrgent,
  LoadAnalyticsSnapshotWidgetData,
  LoadCredentialVerificationQueueWidgetData,
  LoadEscalationQueueWidgetData,
  LoadOpsKpiWidgetData,
  LoadPendingOffersWidgetData,
  LoadReciprocityLeaderboardWidgetData,
  LoadReferralsDashboardWidgetParts,
  NormalizeReferralsWidgetSizeClass,
  OPS_KPI_WIDGET_KEY,
  PENDING_OFFERS_WIDGET_KEY,
  RECIPROCITY_LEADERBOARD_WIDGET_KEY,
  REFERRALS_ENTITIES,
  REFERRALS_FINDER_WIDGET_KEY,
  ReferralsAnalyticsSnapshotWidgetPartComponent,
  ReferralsCredentialVerificationQueueWidgetPartComponent,
  ReferralsEscalationQueueWidgetPartComponent,
  ReferralsFinderWidgetPartComponent,
  ReferralsOpsKpiWidgetPartComponent,
  ReferralsPendingOffersWidgetPartComponent,
  ReferralsReciprocityLeaderboardWidgetPartComponent,
  ReferralsSupplyDemandGapsWidgetPartComponent,
  ReferralsWidgetReader,
  SUPPLY_DEMAND_GAPS_WIDGET_KEY,
} from '../public-api.js';

const dom = new JSDOM('<!doctype html><html><body></body></html>');
Object.assign(globalThis, {
  window: dom.window,
  document: dom.window.document,
  HTMLElement: dom.window.HTMLElement,
  Node: dom.window.Node,
  Event: dom.window.Event,
  CustomEvent: dom.window.CustomEvent,
});

const USER_ID = '11111111-1111-4111-8111-111111111111';
const PROFILE_A_ID = '22222222-2222-4222-8222-222222222222';
const PROFILE_B_ID = '33333333-3333-4333-8333-333333333333';
const PA_ID = '44444444-4444-4444-8444-444444444444';
const JUR_ID = '55555555-5555-4555-8555-555555555555';
const REQ_A_ID = '66666666-6666-4666-8666-666666666666';
const REQ_B_ID = '77777777-7777-4777-8777-777777777777';
const ASN_A_ID = '88888888-8888-4888-8888-888888888888';
const ESC_A_ID = '99999999-9999-4999-8999-999999999999';
const CRED_A_ID = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA';

const EXPECTED_KEYS = [
  PENDING_OFFERS_WIDGET_KEY,
  OPS_KPI_WIDGET_KEY,
  SUPPLY_DEMAND_GAPS_WIDGET_KEY,
  ESCALATION_QUEUE_WIDGET_KEY,
  RECIPROCITY_LEADERBOARD_WIDGET_KEY,
  ANALYTICS_SNAPSHOT_WIDGET_KEY,
  CREDENTIAL_VERIFICATION_QUEUE_WIDGET_KEY,
  REFERRALS_FINDER_WIDGET_KEY,
] as const;

interface MetadataComponentRecord {
  fields: {
    Name: string;
    Namespace: string;
    Version: string;
    Title: string;
    Description: string;
    Type: string;
    Status: string;
    ApprovalStatus: string;
    ExecutionMode: string;
    DriverClass: string;
    Icon: string;
    Category: string;
    SupportedSurfaces: string;
    Specification: {
      name: string;
      driverClass: string;
      defaultColSpan: number;
      supportedSurfaces: string[];
    };
  };
  primaryKey: { ID: string };
}

interface MetadataAppRecord {
  relatedEntities?: {
    'MJ: Components'?: MetadataComponentRecord[];
  };
}

type ProviderStub = IMetadataProvider & IRunViewProvider;

function makeProvider(
  responder: (params: RunViewParams) => RunViewResult,
  currentUserId: string | null = USER_ID,
): ProviderStub {
  const runViewFn = vi.fn(async (params: RunViewParams) => responder(params));
  const runViewsFn = vi.fn(async (paramsList: RunViewParams[]) => paramsList.map((p) => responder(p)));
  return {
    CurrentUser: currentUserId ? { ID: currentUserId, Name: 'Test User' } : null,
    Entities: [],
    EntityByName: () => undefined,
    RunView: runViewFn,
    RunViews: runViewsFn,
  } as object as ProviderStub;
}

function okResult<T>(rows: T[]): RunViewResult<T> {
  return {
    Success: true,
    Results: rows,
    RowCount: rows.length,
    TotalRowCount: rows.length,
    ErrorMessage: '',
    UserViewID: '',
    ExecutionTime: 1,
  };
}

function makeRequest(overrides: Partial<ReferralRequestEntity>): ReferralRequestEntity {
  return {
    ID: REQ_A_ID,
    RequestNumber: 'REF-1001',
    MatterTitle: 'Cross-Border M&A Advisory',
    SeekerName: 'Jordan Lee',
    PracticeAreaID: PA_ID,
    JurisdictionID: JUR_ID,
    Status: 'Routed',
    CurrentCascadeStep: 1,
    SubmittedAt: new Date('2026-12-10T12:00:00Z'),
    ...overrides,
  } as object as ReferralRequestEntity;
}

function makeAssignment(overrides: Partial<ReferralAssignmentEntity>): ReferralAssignmentEntity {
  return {
    ID: ASN_A_ID,
    ReferralRequestID: REQ_A_ID,
    ProfessionalProfileID: PROFILE_A_ID,
    CascadeOrder: 1,
    MatchScore: 91.5,
    ConflictStatus: 'Cleared',
    Status: 'Offered',
    SLADeadlineAt: new Date('2026-12-19T12:00:00Z'),
    ResponseHours: 3.5,
    ...overrides,
  } as object as ReferralAssignmentEntity;
}

function makeProfile(overrides: Partial<ProfessionalProfileEntity>): ProfessionalProfileEntity {
  return {
    ID: PROFILE_A_ID,
    DisplayName: 'Taylor Morgan',
    VerificationStatus: 'Verified',
    IsActive: true,
    ActiveReferralCount: 2,
    MaxConcurrentReferrals: 5,
    ReadinessScore: 88,
    ...overrides,
  } as object as ProfessionalProfileEntity;
}

function makeEscalation(overrides: Partial<ReferralEscalationEntity>): ReferralEscalationEntity {
  return {
    ID: ESC_A_ID,
    ReferralRequestID: REQ_A_ID,
    ReferralAssignmentID: ASN_A_ID,
    EscalationLevel: 2,
    TriggerType: 'SLABreach',
    Status: 'Open',
    RecommendedAction: 'ReassignNextCandidate',
    LinkedTaskID: null,
    RaisedAt: new Date('2026-12-17T12:00:00Z'),
    ...overrides,
  } as object as ReferralEscalationEntity;
}

describe('Referrals dashboard widgets', () => {
  beforeAll(() => {
    try {
      TestBed.initTestEnvironment(BrowserDynamicTestingModule, platformBrowserDynamicTesting());
    } catch {
      // Already initialized by another test file in the same worker.
    }
  });

  it('registers all 8 compiled widgets with BaseDashboardPart and exposes discovery metadata', () => {
    LoadReferralsDashboardWidgetParts();

    const discovered = DiscoverCompiledWidgets(BaseDashboardPart);
    const byKey = new Map(discovered.map((d) => [d.CompiledWidgetClassName, d]));

    for (const key of EXPECTED_KEYS) {
      const reg = MJGlobal.Instance.ClassFactory.GetRegistration(BaseDashboardPart, key);
      expect(reg, `Missing ClassFactory registration for ${key}`).toBeDefined();

      const meta = byKey.get(key);
      expect(meta, `Missing WidgetDiscoveryMetadata for ${key}`).toBeDefined();
      expect(meta?.Kind).toBe('compiled-angular');
      expect(meta?.ApplicationName).toBe('Referrals');
      expect(meta?.Category).toBe('Referrals');
      expect(meta?.SelfHeaded).toBe(true);
      expect(meta?.SupportedSurfaces).toContain('home');
      expect(meta?.SupportedSurfaces).toContain('dashboard');
    }
  });

  it('keeps metadata/applications/.referrals-application.json MJ: Components in parity with compiled widgets', () => {
    LoadReferralsDashboardWidgetParts();
    const appPath = fileURLToPath(
      new URL('../../../../metadata/applications/.referrals-application.json', import.meta.url),
    );
    const apps = JSON.parse(readFileSync(appPath, 'utf8')) as MetadataAppRecord[];
    const components = apps[0]?.relatedEntities?.['MJ: Components'] ?? [];

    expect(components).toHaveLength(EXPECTED_KEYS.length);

    const discovered = DiscoverCompiledWidgets(BaseDashboardPart);
    const discoveredByKey = new Map(discovered.map((d) => [d.CompiledWidgetClassName, d]));
    const seenIds = new Set<string>();
    const uuidRegex = /^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$/;

    for (const comp of components) {
      expect(comp.primaryKey.ID).toMatch(uuidRegex);
      expect(seenIds.has(comp.primaryKey.ID.toLowerCase())).toBe(false);
      seenIds.add(comp.primaryKey.ID.toLowerCase());

      expect(comp.fields.Type).toBe('Widget');
      expect(comp.fields.Status).toBe('Published');
      expect(comp.fields.ApprovalStatus).toBe('Approved');
      expect(comp.fields.ExecutionMode).toBe('Compiled');
      expect(comp.fields.Namespace).toBe('Referrals/Widgets');
      expect(comp.fields.Category).toBe('Referrals');

      const meta = discoveredByKey.get(comp.fields.DriverClass);
      expect(meta, `Metadata DriverClass ${comp.fields.DriverClass} missing in ClassFactory`).toBeDefined();
      expect(comp.fields.Name).toBe(meta?.Name);
      expect(comp.fields.Title).toBe(meta?.Title);
      expect(comp.fields.Icon).toBe(meta?.Icon);
      expect(comp.fields.Specification.driverClass).toBe(comp.fields.DriverClass);
      expect(comp.fields.Specification.defaultColSpan).toBe(meta?.DefaultColSpan);
      expect(comp.fields.SupportedSurfaces.split(',')).toEqual(meta?.SupportedSurfaces);
      expect(comp.fields.Specification.supportedSurfaces).toEqual(meta?.SupportedSurfaces);
    }
  });

  it('uses --mj-* design tokens and avoids hardcoded colors and untyped entity access', () => {
    const widgetFiles = [
      '../lib/widgets/referrals-widget-part-base.ts',
      '../lib/widgets/referrals-dashboard-widgets.component.ts',
      '../lib/widgets/referrals-widget-data.ts',
      '../lib/widgets/referrals-widget-reader.ts',
      '../lib/widgets/index.ts',
    ];
    const forbiddenTypeRe = new RegExp(':' + '\\s*a' + 'ny\\b|\\bas\\s+a' + 'ny\\b');
    for (const relPath of widgetFiles) {
      const src = readFileSync(fileURLToPath(new URL(relPath, import.meta.url)), 'utf8');
      expect(src, `${relPath} must not contain hex colors`).not.toMatch(/#[0-9a-fA-F]{3,8}\b/);
      expect(src, `${relPath} must not contain rgb/rgba colors`).not.toMatch(/\brgba?\(/);
      expect(src, `${relPath} must not use forbidden broad types`).not.toMatch(forbiddenTypeRe);
      expect(src, `${relPath} must not use untyped entity accessors`).not.toMatch(/\.(Get|Set)\(/);
    }
  });

  it('formats SLA countdowns, urgency, escalation countdowns, quarters, and size classes', () => {
    const nowMs = Date.parse('2026-12-18T12:00:00Z');
    expect(FormatSlaCountdown(null, nowMs)).toBe('No SLA');
    expect(FormatSlaCountdown('2026-12-18T11:00:00Z', nowMs)).toBe('Expired');
    expect(FormatSlaCountdown('2026-12-18T12:45:00Z', nowMs)).toBe('45m left');
    expect(FormatSlaCountdown('2026-12-18T15:30:00Z', nowMs)).toBe('3h 30m left');

    expect(IsSlaUrgent(null, nowMs)).toBe(false);
    expect(IsSlaUrgent('2026-12-18T13:30:00Z', nowMs)).toBe(true);
    expect(IsSlaUrgent('2026-12-18T18:00:00Z', nowMs)).toBe(false);

    expect(FormatEscalationCountdown('2026-12-18T09:30:00Z', null, nowMs)).toBe('Triggered 2h 30m ago');
    expect(FormatEscalationCountdown('2026-12-18T09:00:00Z', '2026-12-18T14:15:00Z', nowMs)).toBe('SLA in 2h 15m');
    expect(FormatEscalationCountdown('2026-12-18T09:00:00Z', '2026-12-18T10:30:00Z', nowMs)).toBe('SLA breached 1h 30m ago');

    expect(FormatQuarterLabel({
      Start: new Date('2026-10-01T00:00:00Z'),
      End: new Date('2026-12-31T23:59:59Z'),
    })).toBe('Q4 2026');

    expect(NormalizeReferralsWidgetSizeClass('wide', 'md')).toBe('wide');
    expect(NormalizeReferralsWidgetSizeClass('compact', 'md')).toBe('compact');
    expect(NormalizeReferralsWidgetSizeClass('invalid-size', 'md')).toBe('md');
  });

  it('LoadPendingOffersWidgetData fails closed without a linked profile and maps offers when linked', async () => {
    const unlinkedProvider = makeProvider(() => okResult([]));
    const unlinked = await LoadPendingOffersWidgetData(new ReferralsWidgetReader(unlinkedProvider));
    expect(unlinked.HasProfile).toBe(false);
    expect(unlinked.Offers).toEqual([]);

    const nowMs = Date.parse('2026-12-18T12:00:00Z');
    const linkedProvider = makeProvider((params) => {
      if (params.EntityName === REFERRALS_ENTITIES.ProfessionalProfiles) {
        return okResult([makeProfile({})]);
      }
      if (params.EntityName === REFERRALS_ENTITIES.ReferralAssignments) {
        return okResult([makeAssignment({ SLADeadlineAt: new Date('2026-12-18T13:00:00Z') })]);
      }
      if (params.EntityName === REFERRALS_ENTITIES.ReferralRequests) {
        return okResult([makeRequest({})]);
      }
      return okResult([]);
    });

    const linked = await LoadPendingOffersWidgetData(new ReferralsWidgetReader(linkedProvider), nowMs);
    expect(linked.HasProfile).toBe(true);
    expect(linked.ProfileName).toBe('Taylor Morgan');
    expect(linked.Offers).toHaveLength(1);
    expect(linked.Offers[0].RequestNumber).toBe('REF-1001');
    expect(linked.Offers[0].Urgent).toBe(true);
  });

  it('computes ops KPIs, supply-demand gaps, reciprocity leaderboard, and analytics snapshots', () => {
    const requests = [
      makeRequest({ ID: REQ_A_ID, Status: 'Accepted', CurrentCascadeStep: 2, SubmittedAt: new Date('2026-12-15T12:00:00Z') }),
      makeRequest({ ID: REQ_B_ID, Status: 'Exhausted', CurrentCascadeStep: 3, SubmittedAt: new Date('2026-08-01T12:00:00Z') }),
      makeRequest({ ID: '77777777-7777-4777-8777-777777777778', Status: 'Draft', CurrentCascadeStep: 0, SubmittedAt: null }),
    ];
    const assignments = [
      makeAssignment({ ID: ASN_A_ID, ReferralRequestID: REQ_A_ID, Status: 'Offered', ConflictStatus: 'Cleared', MatchScore: 90, ResponseHours: 2 }),
      makeAssignment({ ID: '88888888-8888-4888-8888-888888888889', ReferralRequestID: REQ_A_ID, Status: 'ConflictRejected', ConflictStatus: 'ConflictFound', MatchScore: 70, ResponseHours: 4 }),
      makeAssignment({ ID: '88888888-8888-4888-8888-888888888890', ReferralRequestID: REQ_B_ID, Status: 'Expired', ConflictStatus: 'Cleared', MatchScore: 80, ResponseHours: 6 }),
    ];
    const escalations = [
      makeEscalation({ Status: 'Open' }),
      makeEscalation({ ID: '99999999-9999-4999-8999-999999999998', Status: 'Resolved' }),
    ];
    const kpis = ComputeOpsKpis(requests, assignments, escalations);
    expect(kpis.TotalRequests).toBe(3);
    expect(kpis.OfferedCount).toBe(1);
    expect(kpis.AcceptedCount).toBe(1);
    expect(kpis.ExhaustedCount).toBe(1);
    expect(kpis.ConflictRejectionCount).toBe(1);
    expect(kpis.ExpiredAssignmentCount).toBe(1);
    expect(kpis.OpenEscalationCount).toBe(1);
    expect(kpis.AcceptanceRatePct).toBeCloseTo(50, 1);
    expect(kpis.AverageCascadeStep).toBe(2);

    const gaps = ComputeSupplyDemandGaps(
      requests,
      [makeProfile({})],
      [{ ID: PA_ID, Name: 'Corporate' } as object as PracticeAreaEntity],
      [{ ID: JUR_ID, Name: 'Delaware' } as object as JurisdictionEntity],
      [{ ProfessionalProfileID: PROFILE_A_ID, PracticeAreaID: PA_ID } as object as ProfessionalPracticeAreaEntity],
      [{ ProfessionalProfileID: PROFILE_A_ID, JurisdictionID: JUR_ID, StandingStatus: 'GoodStanding' } as object as ProfessionalJurisdictionEntity],
    );
    expect(gaps).toHaveLength(1);
    expect(gaps[0].PracticeAreaName).toBe('Corporate');
    expect(gaps[0].JurisdictionName).toBe('Delaware');
    expect(gaps[0].VerifiedSupply).toBe(1);
    expect(gaps[0].ExhaustedDemand).toBe(1);
    expect(gaps[0].GapStatus).toBe('Deficit');

    const reciprocity = ComputeReciprocityRows(
      [
        {
          ProfessionalProfileID: PROFILE_A_ID,
          ReferralsSent: 4,
          ReferralsReceived: 3,
          ReferralsAccepted: 3,
          ReferralsResolved: 2,
          AcceptanceRate: 0.75,
          SLABreachCount: 0,
          ReciprocityIndex: 1.25,
        } as object as ReciprocitySnapshotEntity,
        {
          ProfessionalProfileID: PROFILE_B_ID,
          ReferralsSent: 1,
          ReferralsReceived: 5,
          ReferralsAccepted: 2,
          ReferralsResolved: 1,
          AcceptanceRate: 0.4,
          SLABreachCount: 1,
          ReciprocityIndex: 0.5,
        } as object as ReciprocitySnapshotEntity,
      ],
      [makeProfile({ ID: PROFILE_A_ID, DisplayName: 'Taylor Morgan' }), makeProfile({ ID: PROFILE_B_ID, DisplayName: 'Casey Rivera' })],
    );
    expect(reciprocity[0].DisplayName).toBe('Taylor Morgan');
    expect(reciprocity[0].AcceptanceRatePct).toBeCloseTo(75, 1);
    expect(reciprocity[1].AcceptanceRatePct).toBeCloseTo(40, 1);

    const nowMs = Date.parse('2026-12-18T12:00:00Z');
    const feedbacks = [
      { ReferralRequestID: REQ_A_ID, Rating: 5 } as object as ReferralFeedbackEntity,
      { ReferralRequestID: REQ_B_ID, Rating: 3 } as object as ReferralFeedbackEntity,
    ];
    const snap30 = ComputeAnalyticsSnapshot('30d', requests, assignments, feedbacks, nowMs);
    expect(snap30.TotalRequests).toBe(1);
    expect(snap30.AverageRating).toBe(5);
    expect(snap30.MedianResponseHours).toBe(3);
    expect(snap30.ConflictClearanceRatePct).toBeCloseTo(50, 1);

    const snapAll = ComputeAnalyticsSnapshot('all', requests, assignments, feedbacks, nowMs);
    expect(snapAll.TotalRequests).toBe(3);
    expect(snapAll.AverageRating).toBe(4);
    expect(snapAll.Funnel).toHaveLength(4);
  });

  it('loads ops KPIs, escalations, reciprocity leaderboard, analytics snapshot, and credential queue via reader', async () => {
    const nowMs = Date.parse('2026-12-18T12:00:00Z');
    const provider = makeProvider((params) => {
      switch (params.EntityName) {
        case REFERRALS_ENTITIES.ReferralRequests:
          return okResult([makeRequest({ Status: 'Exhausted' })]);
        case REFERRALS_ENTITIES.ReferralAssignments:
          return okResult([makeAssignment({})]);
        case REFERRALS_ENTITIES.ReferralEscalations:
          return okResult([makeEscalation({ RaisedAt: new Date('2026-12-16T12:00:00Z') })]);
        case REFERRALS_ENTITIES.ReciprocitySnapshots:
          return okResult([{
            ProfessionalProfileID: PROFILE_A_ID,
            ReferralsSent: 2,
            ReferralsReceived: 2,
            ReferralsAccepted: 2,
            ReferralsResolved: 1,
            AcceptanceRate: 1,
            SLABreachCount: 0,
            ReciprocityIndex: 1.0,
          } as object as ReciprocitySnapshotEntity]);
        case REFERRALS_ENTITIES.ProfessionalProfiles:
          return okResult([makeProfile({})]);
        case REFERRALS_ENTITIES.ProfessionalCredentials:
          return okResult([{
            ID: CRED_A_ID,
            ProfessionalProfileID: PROFILE_A_ID,
            CredentialCode: 'BAR-CA-1234',
            CredentialName: 'State Bar License',
            ProviderKey: 'Manual',
            VerificationStatus: 'Pending',
            ExpiresAt: null,
          } as object as ProfessionalCredentialEntity]);
        case REFERRALS_ENTITIES.ReferralFeedbacks:
          return okResult([]);
        default:
          return okResult([]);
      }
    });
    const reader = new ReferralsWidgetReader(provider);

    const kpis = await LoadOpsKpiWidgetData(reader);
    expect(kpis.TotalRequests).toBe(1);

    const escalations = await LoadEscalationQueueWidgetData(reader, nowMs);
    expect(escalations.OpenCount).toBe(1);
    expect(escalations.BreachesLast7Days).toBe(1);
    expect(escalations.ExhaustedRequestCount).toBe(1);
    expect(escalations.Items[0].RequestNumber).toBe('REF-1001');

    const leaderboard = await LoadReciprocityLeaderboardWidgetData(reader);
    expect(leaderboard.Rows).toHaveLength(1);
    expect(leaderboard.Rows[0].DisplayName).toBe('Taylor Morgan');

    const analytics = await LoadAnalyticsSnapshotWidgetData(reader, 'all', nowMs);
    expect(analytics.TotalRequests).toBe(1);

    const creds = await LoadCredentialVerificationQueueWidgetData(reader);
    expect(creds).toHaveLength(1);
    expect(creds[0].ProfileName).toBe('Taylor Morgan');
    expect(creds[0].CredentialCode).toBe('BAR-CA-1234');
  });

  it('renders OpsKpiWidget and ReferralsFinderWidgetPartComponent with Panel and WidgetHostProps', async () => {
    await TestBed.configureTestingModule({
      imports: [
        ReferralsPendingOffersWidgetPartComponent,
        ReferralsOpsKpiWidgetPartComponent,
        ReferralsSupplyDemandGapsWidgetPartComponent,
        ReferralsEscalationQueueWidgetPartComponent,
        ReferralsReciprocityLeaderboardWidgetPartComponent,
        ReferralsAnalyticsSnapshotWidgetPartComponent,
        ReferralsCredentialVerificationQueueWidgetPartComponent,
        ReferralsFinderWidgetPartComponent,
      ],
    }).compileComponents();

    const kpiFixture = TestBed.createComponent(ReferralsOpsKpiWidgetPartComponent);
    const kpiComp = kpiFixture.componentInstance;
    kpiComp.Provider = makeProvider((params) => {
      switch (params.EntityName) {
        case REFERRALS_ENTITIES.ReferralRequests:
          return okResult([
            makeRequest({ ID: REQ_A_ID, Status: 'Accepted', CurrentCascadeStep: 1 }),
            makeRequest({ ID: REQ_B_ID, Status: 'Exhausted', CurrentCascadeStep: 2 }),
          ]);
        case REFERRALS_ENTITIES.ReferralAssignments:
          return okResult([makeAssignment({ Status: 'Offered' })]);
        case REFERRALS_ENTITIES.ReferralEscalations:
          return okResult([makeEscalation({ Status: 'Open' })]);
        default:
          return okResult([]);
      }
    });
    kpiComp.Panel = {
      id: 'panel-ops-kpi',
      title: 'Team Ops Snapshot',
      type: 'component',
      config: {},
      position: { row: 0, col: 0, rowSpan: 3, colSpan: 6 },
    };
    kpiFixture.detectChanges();
    await kpiComp.loadContent();
    kpiFixture.detectChanges();
    const kpiText = kpiFixture.nativeElement.textContent as string;
    expect(kpiText).toContain('Team Ops Snapshot');
    expect(kpiText).toContain('Total Requests');
    expect(kpiText).toContain('2');
    expect(kpiText).toContain('Open Escalations');

    const finderFixture = TestBed.createComponent(ReferralsFinderWidgetPartComponent);
    const finderComp = finderFixture.componentInstance;
    finderComp.WidgetHostProps = {
      surface: 'home',
      sizeClass: 'wide',
      placementId: 'place-finder-1',
      userSettings: {
        domain: 'Financial',
        accentColor: 'var(--mj-status-info)',
      },
    };
    expect(finderComp.DomainSetting).toBe('Financial');
    expect(finderComp.AccentColorSetting).toBe('var(--mj-status-info)');
    expect(finderComp.SurfaceKind).toBe('home');
    expect(finderComp.PlacementId).toBe('place-finder-1');
  });
});
