import '@angular/compiler';
import { TestBed } from '@angular/core/testing';
import {
  BrowserDynamicTestingModule,
  platformBrowserDynamicTesting,
} from '@angular/platform-browser-dynamic/testing';
import { JSDOM } from 'jsdom';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';

const dom = new JSDOM('<!doctype html><html><body></body></html>');
Object.assign(globalThis, {
  window: dom.window,
  document: dom.window.document,
  HTMLElement: dom.window.HTMLElement,
  Node: dom.window.Node,
  Event: dom.window.Event,
  CustomEvent: dom.window.CustomEvent,
  KeyboardEvent: dom.window.KeyboardEvent,
});

const mockCurrentUser = {
  ID: '50000000-0000-4000-8000-000000000077',
  Name: 'Primitives Coordinator',
  UserRoles: [{ Role: 'Association Admin' }],
};
const settingsStore = new Map<string, string>();
const runViewMock = vi.fn();
const runViewsMock = vi.fn();

const mockMetadataProvider = {
  CurrentUser: mockCurrentUser,
  Entities: [],
  EntityByName: () => undefined,
  RunView: runViewMock,
  RunViews: runViewsMock,
};

vi.mock('@memberjunction/core', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@memberjunction/core')>();
  class MockRunView {
    static FromMetadataProvider() {
      return new MockRunView();
    }
    RunView = runViewMock;
    RunViews = runViewsMock;
  }
  return {
    ...actual,
    Metadata: class {
      static get Provider() {
        return mockMetadataProvider;
      }
      get CurrentUser() {
        return mockCurrentUser;
      }
    },
    RunView: MockRunView,
  };
});

vi.mock('@memberjunction/core-entities', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@memberjunction/core-entities')>();
  const { of } = await import('rxjs');
  return {
    ...actual,
    UserInfoEngine: {
      ...actual.UserInfoEngine,
      get Instance() {
        return {
          UserNotifications$: of([]),
          UserNotificationsIfPermitted: [],
          GetSetting: (key: string) => settingsStore.get(key),
          SetSetting: async (key: string, value: string) => {
            settingsStore.set(key, value);
            return true;
          },
        };
      },
    },
  };
});

vi.mock('@memberjunction/ng-shared', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@memberjunction/ng-shared')>();
  return {
    ...actual,
    BaseResourceComponent: class {
      ngOnInit(): void {}
      NotifyLoadStarted(): void {}
      NotifyLoadComplete(): void {}
    },
    NavigationService: class {
      OpenEntityRecord = vi.fn();
      OpenNavItemByName = vi.fn();
    },
  };
});

import { NavigationService } from '@memberjunction/ng-shared';
import {
  type JurisdictionEntity,
  type PracticeAreaEntity,
  type ProfessionalJurisdictionEntity,
  type ProfessionalPracticeAreaEntity,
  type ProfessionalProfileEntity,
  type ReciprocitySnapshotEntity,
  type ReferralAssignmentEntity,
  type ReferralEscalationEntity,
  type ReferralFeedbackEntity,
  type ReferralRequestEntity,
  ReferralsEngineBase,
} from '@mj-biz-apps/referrals-entities';
import { ReferralsEscalationConsoleComponent } from '../lib/components/escalation-console.component.js';
import { ReferralsOpsTelemetryComponent } from '../lib/components/ops-telemetry.component.js';
import { ReferralsProInboxComponent } from '../lib/components/pro-inbox.component.js';
import { ReferralsReciprocityScorecardComponent } from '../lib/components/reciprocity-scorecard.component.js';
import { ReferralsReportGalleryComponent } from '../lib/components/report-gallery.component.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '../../../..');
const ngPkgDir = path.join(repoRoot, 'packages/Angular');

const UPGRADED_COMPONENT_PATHS = [
  'src/lib/components/escalation-console.component.ts',
  'src/lib/components/reciprocity-scorecard.component.ts',
  'src/lib/components/ops-telemetry.component.ts',
  'src/lib/components/report-gallery.component.ts',
  'src/lib/components/pro-inbox.component.ts',
] as const;

async function createAndInitComponent<T extends { ngOnInit(): Promise<void> }>(
  componentType: new () => T,
): Promise<{ fixture: ReturnType<typeof TestBed.createComponent<T>>; cmp: T }> {
  let initPromise: Promise<void> | undefined;
  const origNgOnInit = componentType.prototype.ngOnInit;
  const spy = vi.spyOn(componentType.prototype, 'ngOnInit').mockImplementation(function (this: T) {
    initPromise = origNgOnInit.call(this);
    return initPromise;
  });
  const fixture = TestBed.createComponent(componentType);
  fixture.detectChanges();
  spy.mockRestore();
  if (initPromise) {
    await initPromise;
  }
  fixture.detectChanges();
  return { fixture, cmp: fixture.componentInstance };
}

describe('S6 Referrals Dashboards Primitives Adoption (S1-AC-1 .. S1-AC-3)', () => {
  beforeAll(() => {
    try {
      TestBed.initTestEnvironment(BrowserDynamicTestingModule, platformBrowserDynamicTesting());
    } catch {
      // Already initialized
    }
  });

  beforeEach(() => {
    TestBed.resetTestingModule();
    settingsStore.clear();
    runViewMock.mockReset();
    runViewsMock.mockReset();
    ReferralsEngineBase.Instance.InvalidateCache();
    vi.restoreAllMocks();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('S1-AC-1: packages/Angular/package.json declares ui-primitives-core & ng-dashboard-viewer at ^6.3.0-edge.1 with no exact 21.1.3 @angular/* pins', () => {
    const pkg = JSON.parse(fs.readFileSync(path.join(ngPkgDir, 'package.json'), 'utf8')) as {
      peerDependencies?: Record<string, string>;
      devDependencies?: Record<string, string>;
      dependencies?: Record<string, string>;
    };
    const peer = pkg.peerDependencies ?? {};
    const dev = pkg.devDependencies ?? {};

    expect(peer['@memberjunction/ui-primitives-core']).toBe('^6.3.0-edge.1');
    expect(peer['@memberjunction/ng-dashboard-viewer']).toBe('^6.3.0-edge.1');
    expect(dev['@memberjunction/ui-primitives-core']).toBe('^6.3.0-edge.1');
    expect(dev['@memberjunction/ng-dashboard-viewer']).toBe('^6.3.0-edge.1');

    for (const section of [pkg.dependencies ?? {}, peer, dev]) {
      for (const [depName, range] of Object.entries(section)) {
        if (depName.startsWith('@angular/')) {
          expect(range, `${depName} must use caret pin ^21.1.3`).not.toBe('21.1.3');
          expect(range.startsWith('^'), `${depName} must start with ^`).toBe(true);
        }
      }
    }
  });

  it('S1-AC-2 & S1-AC-3: all five upgraded components compose @memberjunction/ui-primitives-core/angular, use --mj-* tokens only, and pass hygiene scans', () => {
    const rawColorRegex = /#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(/;
    const nonFa6Regex = /\b(?:fa-regular|fa-light|fa-duotone|fa-thin|fas|far|fal|fab)\s+fa-/;
    const anyTypeRegex = new RegExp(':\\s*a' + 'ny\\b|\\bas\\s+a' + 'ny\\b|<a' + 'ny>|as\\s+unk' + 'nown\\b');
    const dotGetSetRegex = /\.(Get|Set)\(/;

    for (const relPath of UPGRADED_COMPONENT_PATHS) {
      const fullPath = path.join(ngPkgDir, relPath);
      const src = fs.readFileSync(fullPath, 'utf8');

      expect(src, `${relPath} must import from @memberjunction/ui-primitives-core/angular`).toContain(
        '@memberjunction/ui-primitives-core/angular',
      );
      expect(src, `${relPath} must wrap root in mj-surface Level="bare" [Frameless]="true" Padding="none"`).toContain(
        '<mj-surface',
      );
      expect(src).toContain('Level="bare"');
      expect(src).toContain('[Frameless]="true"');
      expect(src).toContain('Padding="none"');
      expect(src, `${relPath} must use --mj-* tokens`).toContain('--mj-');

      expect(src, `${relPath} contains raw color literal`).not.toMatch(rawColorRegex);
      expect(src, `${relPath} contains non-FA6 icon`).not.toMatch(nonFa6Regex);
      expect(src, `${relPath} contains forbidden type/cast`).not.toMatch(anyTypeRegex);
      expect(src, `${relPath} contains localStorage`).not.toContain('localStorage');
      expect(src, `${relPath} contains .Get()/.Set()`).not.toMatch(dotGetSetRegex);
    }
  });

  it('S1-AC-3: README, changeset, and workspace-safe vitest.config.ts exist on disk', () => {
    const readmePath = path.join(ngPkgDir, 'README.md');
    const changesetPath = path.join(repoRoot, '.changeset/s6-referrals-primitives-adoption.md');
    const vitestCfgPath = path.join(ngPkgDir, 'vitest.config.ts');
    expect(fs.existsSync(readmePath)).toBe(true);
    expect(fs.readFileSync(readmePath, 'utf8')).toContain('@memberjunction/ui-primitives-core/angular');
    expect(fs.existsSync(changesetPath)).toBe(true);
    expect(fs.readFileSync(changesetPath, 'utf8')).toContain('@mj-biz-apps/referrals-ng');
    expect(fs.existsSync(vitestCfgPath)).toBe(true);
    const vitestCfg = fs.readFileSync(vitestCfgPath, 'utf8');
    expect(vitestCfg).toContain("'@angular/core'");
    expect(vitestCfg).toContain("'@memberjunction/global'");
    expect(vitestCfg).toContain('ui-primitives-core');
  });

  it('ReferralsEscalationConsoleComponent renders mj-surface, mj-stat-tile, mj-card, mj-badge, mj-row, and mj-icon for populated and empty queues', async () => {
    const esc: ReferralEscalationEntity = {
      ID: 'e-100',
      ReferralRequestID: 'req-100',
      ReferralAssignmentID: null,
      EscalationLevel: 2,
      TriggerType: 'CascadeExhausted',
      Status: 'Open',
      RecommendedAction: 'ExpandPracticeArea',
      Notes: 'All candidates exhausted',
      RaisedAt: new Date('2026-11-28T10:00:00.000Z'),
      AcknowledgedAt: null,
      ResolvedAt: null,
      DedupKey: null,
      LinkedTaskID: null,
      AcknowledgedByPersonID: null,
      ResolvedByPersonID: null,
      ResolutionNotes: null,
      AIRationaleJSON: JSON.stringify({
        Source: 'AI',
        Summary: 'Expand to parent practice area.',
        Rationale: 'No remaining capacity.',
        GeneratedAt: '2026-11-28T10:05:00.000Z',
      }),
    } as ReferralEscalationEntity;

    runViewsMock.mockImplementation(async (queries: Array<{ EntityName: string }>) => {
      if (queries[0]?.EntityName === 'MJ_BizApps_Referrals: Referral Requests') {
        return [{ Success: true, Results: [{ ID: 'req-100', RequestNumber: 'REF-100', MatterTitle: 'Trade Dispute', SeekerName: 'Sam Lee' }] }];
      }
      return [
        { Success: true, Results: [esc] },
        { Success: true, Results: [esc] },
        { Success: true, Results: [{ ID: 'req-100' }] },
      ];
    });

    TestBed.configureTestingModule({
      imports: [ReferralsEscalationConsoleComponent],
      providers: [{ provide: NavigationService, useValue: { OpenEntityRecord: vi.fn() } }],
    });
    const { fixture, cmp } = await createAndInitComponent(ReferralsEscalationConsoleComponent);

    const host: HTMLElement = fixture.nativeElement;
    expect(host.querySelector('mj-surface.mj-surface-bare.mj-surface-frameless')).not.toBeNull();
    expect(host.querySelectorAll('mj-stat-tile').length).toBe(3);
    expect(host.querySelectorAll('mj-card').length).toBeGreaterThanOrEqual(2);
    expect(host.querySelectorAll('mj-badge').length).toBeGreaterThanOrEqual(3);
    expect(host.querySelectorAll('mj-row').length).toBeGreaterThanOrEqual(2);
    expect(host.querySelectorAll('mj-icon').length).toBeGreaterThanOrEqual(1);
    expect(host.textContent).toContain('REF-100');

    // Empty-state boundary check
    runViewsMock.mockResolvedValue([
      { Success: true, Results: [] },
      { Success: true, Results: [] },
      { Success: true, Results: [] },
    ]);
    await cmp.Refresh();
    fixture.detectChanges();
    expect(host.querySelectorAll('mj-stat-tile').length).toBe(2);
    expect(host.textContent).toContain('The queue is clear');
    fixture.destroy();
  });

  it('ReferralsReciprocityScorecardComponent renders primitives with populated snapshots and zero-state boundary KPIs', async () => {
    const profile = { ID: 'p-1', DisplayName: 'Claire Dubois', ReadinessScore: 94 } as ProfessionalProfileEntity;
    const snap = {
      ProfessionalProfileID: 'p-1',
      ReferralsSent: 14,
      ReferralsReceived: 18,
      ReferralsAccepted: 17,
      ReferralsResolved: 16,
      AcceptanceRate: 0.944,
      MedianResponseHours: 2.4,
      SLABreachCount: 0,
      ReciprocityIndex: 1.285,
      AttributedFeeTotal: 38400,
    } as ReciprocitySnapshotEntity;

    let returnEmpty = false;
    runViewMock.mockImplementation(async (params: { EntityName: string }) => {
      if (returnEmpty) {
        return { Success: true, Results: [] };
      }
      if (params.EntityName === 'MJ_BizApps_Referrals: Reciprocity Snapshots') {
        return { Success: true, Results: [snap] };
      }
      return { Success: true, Results: [profile] };
    });

    TestBed.configureTestingModule({
      imports: [ReferralsReciprocityScorecardComponent],
      providers: [{ provide: NavigationService, useValue: { OpenEntityRecord: vi.fn() } }],
    });
    const { fixture, cmp } = await createAndInitComponent(ReferralsReciprocityScorecardComponent);

    const host: HTMLElement = fixture.nativeElement;
    expect(host.querySelector('mj-surface.mj-surface-bare.mj-surface-frameless')).not.toBeNull();
    expect(host.querySelectorAll('mj-stat-tile')).toHaveLength(4);
    expect(host.querySelectorAll('mj-card')).toHaveLength(1);
    expect(host.querySelectorAll('mj-row').length).toBeGreaterThanOrEqual(1);
    expect(host.querySelectorAll('mj-badge').length).toBeGreaterThanOrEqual(2);
    expect(host.querySelectorAll('mj-icon').length).toBeGreaterThanOrEqual(1);
    expect(cmp.FormattedAvgAcceptanceRate).toBe('94.4%');
    expect(cmp.FormattedTotalAttributedFees).toBe('38,400');

    // Empty-state boundary KPI values
    returnEmpty = true;
    await cmp.Refresh();
    fixture.detectChanges();
    expect(cmp.Rows).toHaveLength(0);
    expect(cmp.FormattedAvgAcceptanceRate).toBe('0%');
    expect(cmp.FormattedTotalAttributedFees).toBe('0');
    expect(host.textContent).toContain('No reciprocity snapshots');
    fixture.destroy();
  });

  it('ReferralsReciprocityScorecardComponent discards stale Refresh responses when a newer empty Refresh finishes first', async () => {
    const profile = { ID: 'p-1', DisplayName: 'Claire Dubois', ReadinessScore: 94 } as ProfessionalProfileEntity;
    const snap = {
      ProfessionalProfileID: 'p-1',
      ReferralsSent: 14,
      ReferralsReceived: 18,
      ReferralsAccepted: 17,
      ReferralsResolved: 16,
      AcceptanceRate: 0.944,
      MedianResponseHours: 2.4,
      SLABreachCount: 0,
      ReciprocityIndex: 1.285,
      AttributedFeeTotal: 38400,
    } as ReciprocitySnapshotEntity;

    let signalProfilesStarted: (() => void) | undefined;
    const profilesStarted = new Promise<void>((resolve) => {
      signalProfilesStarted = resolve;
    });
    let releaseSlowProfiles: (() => void) | undefined;
    let snapshotCallCount = 0;

    runViewMock.mockImplementation(async (params: { EntityName: string }) => {
      if (params.EntityName === 'MJ_BizApps_Referrals: Professional Profiles') {
        signalProfilesStarted?.();
        await new Promise<void>((resolve) => {
          releaseSlowProfiles = resolve;
        });
        return { Success: true, Results: [profile] };
      }
      snapshotCallCount += 1;
      return { Success: true, Results: snapshotCallCount === 1 ? [snap] : [] };
    });

    TestBed.configureTestingModule({
      imports: [ReferralsReciprocityScorecardComponent],
      providers: [{ provide: NavigationService, useValue: { OpenEntityRecord: vi.fn() } }],
    });
    const fixture = TestBed.createComponent(ReferralsReciprocityScorecardComponent);
    const cmp = fixture.componentInstance;

    const slowRefresh = cmp.Refresh();
    await profilesStarted;
    await cmp.Refresh();
    expect(cmp.Rows).toHaveLength(0);

    releaseSlowProfiles?.();
    await slowRefresh;
    expect(cmp.Rows).toHaveLength(0);
    fixture.destroy();
  });

  it('ReferralsOpsTelemetryComponent renders primitives, interactive Open Escalations stat tile, and empty boundary state', async () => {
    const paId = '10000000-0000-4000-8000-000000000001';
    const jurId = '20000000-0000-4000-8000-000000000001';
    const proId = '40000000-0000-4000-8000-000000000001';

    runViewsMock.mockImplementation(async (views: Array<{ EntityName: string }>) =>
      views.map((v) => {
        if (v.EntityName === 'MJ_BizApps_Referrals: Referral Requests') {
          return {
            Success: true,
            Results: [
              { ID: 'r-1', RequestNumber: 'REF-1', MatterTitle: 'Export Audit', PracticeAreaID: paId, JurisdictionID: jurId, Status: 'Accepted', CurrentCascadeStep: 1 },
            ] as ReferralRequestEntity[],
          };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          return { Success: true, Results: [{ ID: 'a-1', Status: 'Offered' }] as ReferralAssignmentEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Practice Areas') {
          return { Success: true, Results: [{ ID: paId, Name: 'Trade Compliance', IsActive: true }] as PracticeAreaEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Jurisdictions') {
          return { Success: true, Results: [{ ID: jurId, Name: 'France', IsActive: true }] as JurisdictionEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return { Success: true, Results: [{ ID: proId, IsActive: true, VerificationStatus: 'Verified' }] as ProfessionalProfileEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Professional Practice Areas') {
          return { Success: true, Results: [{ ProfessionalProfileID: proId, PracticeAreaID: paId }] as ProfessionalPracticeAreaEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Professional Jurisdictions') {
          return { Success: true, Results: [{ ProfessionalProfileID: proId, JurisdictionID: jurId, StandingStatus: 'GoodStanding' }] as ProfessionalJurisdictionEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Referral Escalations') {
          return { Success: true, Results: [{ ID: 'e-1', Status: 'Open' }] as ReferralEscalationEntity[] };
        }
        return { Success: true, Results: [] };
      }),
    );

    const openNavSpy = vi.fn();
    TestBed.configureTestingModule({
      imports: [ReferralsOpsTelemetryComponent],
      providers: [{ provide: NavigationService, useValue: { OpenEntityRecord: vi.fn(), OpenNavItemByName: openNavSpy } }],
    });
    const { fixture, cmp } = await createAndInitComponent(ReferralsOpsTelemetryComponent);

    const host: HTMLElement = fixture.nativeElement;
    expect(host.querySelector('mj-surface.mj-surface-bare.mj-surface-frameless')).not.toBeNull();
    expect(host.querySelectorAll('mj-stat-tile')).toHaveLength(9);
    expect(host.querySelectorAll('mj-card')).toHaveLength(2);
    expect(host.querySelectorAll('mj-row').length).toBeGreaterThanOrEqual(2);
    expect(host.querySelectorAll('mj-badge').length).toBeGreaterThanOrEqual(4);
    expect(host.querySelectorAll('mj-icon').length).toBeGreaterThanOrEqual(2);

    const interactiveTile = host.querySelector('mj-stat-tile.mj-stat-tile-interactive') as HTMLElement;
    expect(interactiveTile).not.toBeNull();
    interactiveTile.click();
    expect(openNavSpy).toHaveBeenCalledWith('Escalations');

    // Empty-state boundary check
    runViewsMock.mockImplementation(async (views: Array<{ EntityName: string }>) =>
      views.map(() => ({ Success: true, Results: [] })),
    );
    await cmp.Refresh();
    fixture.detectChanges();
    expect(cmp.FormattedAcceptanceRatePct).toBe('0%');
    expect(cmp.FormattedAverageCascadeStep).toBe('0.0');
    expect(host.textContent).toContain('No referral requests found');
    fixture.destroy();
  });

  it('ReferralsReportGalleryComponent renders primitives across KPI tiles, chart cards, bar rows, badges, and empty fallback', async () => {
    const paId = '10000000-0000-4000-8000-000000000001';
    const jurId = '20000000-0000-4000-8000-000000000001';
    const proId = '40000000-0000-4000-8000-000000000001';

    runViewsMock.mockImplementation(async (views: Array<{ EntityName: string }>) =>
      views.map((v) => {
        if (v.EntityName === 'MJ_BizApps_Referrals: Practice Areas') {
          return { Success: true, Results: [{ ID: paId, Name: 'Export Law', Category: 'Trade', IsActive: true }] as PracticeAreaEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Jurisdictions') {
          return { Success: true, Results: [{ ID: jurId, Name: 'France', IsActive: true }] as JurisdictionEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Referral Requests') {
          return { Success: true, Results: [{ ID: 'req-1', PracticeAreaID: paId, JurisdictionID: jurId, Status: 'Completed', SubmittedAt: new Date() }] as ReferralRequestEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Referral Assignments') {
          return {
            Success: true,
            Results: [
              { ID: 'a-1', ReferralRequestID: 'req-1', CascadeOrder: 1, Status: 'Accepted', MatchScore: 95, ConflictStatus: 'Cleared', OfferedAt: new Date(Date.now() - 3600_000), RespondedAt: new Date() },
            ] as ReferralAssignmentEntity[],
          };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Referral Feedbacks') {
          return { Success: true, Results: [{ ID: 'fb-1', ReferralRequestID: 'req-1', Rating: 5 }] as ReferralFeedbackEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Professional Profiles') {
          return { Success: true, Results: [{ ID: proId, DisplayName: 'Claire Dubois', FirmName: 'ICF Advisory', TotalAcceptedCount: 3, TotalCompletedCount: 2, IsActive: true, VerificationStatus: 'Verified', AvailabilityStatus: 'Available' }] as ProfessionalProfileEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Professional Practice Areas') {
          return { Success: true, Results: [{ ProfessionalProfileID: proId, PracticeAreaID: paId }] as ProfessionalPracticeAreaEntity[] };
        }
        if (v.EntityName === 'MJ_BizApps_Referrals: Professional Jurisdictions') {
          return { Success: true, Results: [{ ProfessionalProfileID: proId, JurisdictionID: jurId }] as ProfessionalJurisdictionEntity[] };
        }
        return { Success: true, Results: [] };
      }),
    );

    TestBed.configureTestingModule({
      imports: [ReferralsReportGalleryComponent],
      providers: [{ provide: NavigationService, useValue: { OpenEntityRecord: vi.fn() } }],
    });
    const { fixture, cmp } = await createAndInitComponent(ReferralsReportGalleryComponent);

    const host: HTMLElement = fixture.nativeElement;
    expect(host.querySelector('mj-surface.mj-surface-bare.mj-surface-frameless')).not.toBeNull();
    expect(host.querySelectorAll('mj-stat-tile')).toHaveLength(5);
    expect(host.querySelectorAll('mj-card')).toHaveLength(6);
    expect(host.querySelectorAll('mj-row').length).toBeGreaterThanOrEqual(4);
    expect(host.querySelectorAll('mj-badge').length).toBeGreaterThanOrEqual(2);
    expect(host.querySelectorAll('mj-icon').length).toBeGreaterThanOrEqual(6);

    // Empty-domain boundary check
    cmp.SetDomain('Medical');
    fixture.detectChanges();
    expect(cmp.TotalRequests).toBe(0);
    expect(cmp.AcceptanceRate).toBe(0);
    expect(cmp.AverageRating).toBe(0);
    fixture.destroy();
  });

  it('ReferralsProInboxComponent renders primitives with interactive lead mj-row, conflict mj-row, badges, and zero WCAG nested-control errors', async () => {
    const profileId = '40000000-0000-4000-8000-000000000077';
    const requestId = '60000000-0000-4000-8000-000000000077';
    const assignmentId = '70000000-0000-4000-8000-000000000077';
    const consoleErrSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

    runViewMock.mockImplementation(async (params: { EntityName: string }) => {
      if (params.EntityName === 'MJ_BizApps_Referrals: Professional Profiles') {
        return {
          Success: true,
          Results: [
            {
              ID: profileId,
              UserID: mockCurrentUser.ID,
              AvailabilityStatus: 'Available',
              ReadinessScore: 94,
              ActiveReferralCount: 1,
              MaxConcurrentReferrals: 5,
            },
          ],
        };
      }
      return {
        Success: true,
        Results: [
          {
            ID: assignmentId,
            ReferralRequestID: requestId,
            ProfessionalProfileID: profileId,
            CascadeOrder: 1,
            Status: 'Offered',
            MatchScore: 96.4,
            ConflictStatus: 'Cleared',
            SLADeadlineAt: new Date(Date.now() + 4 * 3600_000),
          },
        ],
      };
    });
    runViewsMock.mockResolvedValue([
      { Success: true, Results: [{ ID: requestId, RequestNumber: 'ICF-1', MatterTitle: 'Customs Hold', SeekerName: 'Lucia', MatterSummary: 'Raw milk clearance.' }] },
      { Success: true, Results: [{ ID: 'cp-1', PartyName: 'Alpine Bulk Importers LLC', PartyRole: 'Adverse' }] },
    ]);

    TestBed.configureTestingModule({
      imports: [ReferralsProInboxComponent],
      providers: [{ provide: NavigationService, useValue: { OpenEntityRecord: vi.fn(), OpenNavItemByName: vi.fn() } }],
    });
    const { fixture, cmp } = await createAndInitComponent(ReferralsProInboxComponent);

    const host: HTMLElement = fixture.nativeElement;
    expect(host.querySelector('mj-surface.mj-surface-bare.mj-surface-frameless')).not.toBeNull();
    expect(host.querySelectorAll('mj-card')).toHaveLength(2);
    expect(host.querySelectorAll('mj-row.lead-item.mj-row-interactive')).toHaveLength(1);
    expect(host.querySelectorAll('mj-row.party-row')).toHaveLength(1);
    expect(host.querySelectorAll('mj-badge').length).toBeGreaterThanOrEqual(3);
    expect(host.querySelectorAll('mj-icon').length).toBeGreaterThanOrEqual(1);
    expect(consoleErrSpy).not.toHaveBeenCalledWith(expect.stringContaining('WCAG 4.1.2'));

    // Empty inbox boundary check
    runViewMock.mockResolvedValue({ Success: true, Results: [] });
    await cmp.Refresh();
    fixture.detectChanges();
    expect(cmp.Assignments).toHaveLength(0);
    expect(host.textContent).toContain('No referral leads match the current filter');
    fixture.destroy();
  });
});
