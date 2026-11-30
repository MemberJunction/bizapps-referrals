#!/usr/bin/env node
/**
 * Headless Chromium Playwright Before/After Verification Harness for BizApps Referrals Dashboards:
 *   1. escalation-console  (ReferralsEscalationConsoleComponent)
 *   2. reciprocity-scorecard (ReferralsReciprocityScorecardComponent)
 *   3. ops-telemetry       (ReferralsOpsTelemetryComponent)
 *   4. report-gallery      (ReferralsReportGalleryComponent)
 *   5. pro-inbox           (ReferralsProInboxComponent)
 *
 * Supports `--mode before|after` and `--dist-dir <path>` so the exact same harness builds and
 * renders both the base (`origin/next`) components and the primitive-migrated (`HEAD`) components
 * in real Chromium, captures full-page PNG screenshots, checks zero colored left-borders / heavy
 * outlines / blank icons / horizontal overflow / console errors, and diffs layout geometry.
 */
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import { dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(__dirname, '../../../../..');
const DEFAULT_DIST_DIR = join(REPO_ROOT, 'packages', 'Angular', 'dist');
const DEFAULT_OUT_DIR = join(__dirname, 'screenshots');

function parseArgs(argv) {
  const opts = {
    mode: 'after',
    distDir: DEFAULT_DIST_DIR,
    outDir: DEFAULT_OUT_DIR,
    compareReport: null,
    reportPath: null,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--mode' && argv[i + 1]) {
      opts.mode = argv[++i];
    } else if (arg === '--dist-dir' && argv[i + 1]) {
      opts.distDir = resolve(argv[++i]);
    } else if (arg === '--out-dir' && argv[i + 1]) {
      opts.outDir = resolve(argv[++i]);
    } else if (arg === '--compare' && argv[i + 1]) {
      opts.compareReport = resolve(argv[++i]);
    } else if (arg === '--report-out' && argv[i + 1]) {
      opts.reportPath = resolve(argv[++i]);
    }
  }
  if (opts.mode !== 'before' && opts.mode !== 'after') {
    throw new Error(`Invalid --mode '${opts.mode}'; expected 'before' or 'after'.`);
  }
  return opts;
}

function searchRoots() {
  return [
    REPO_ROOT,
    resolve(REPO_ROOT, '..'),
    resolve(REPO_ROOT, '../..'),
    resolve(REPO_ROOT, '../../..'),
  ];
}

function resolvePackageDir(pkgName) {
  const req = createRequire(import.meta.url);
  try {
    return dirname(req.resolve(`${pkgName}/package.json`));
  } catch {
    // Fallback across joined workspace / pnpm store
  }
  const parts = pkgName.split('/');
  for (const root of searchRoots()) {
    const direct = join(root, 'node_modules', ...parts);
    if (existsSync(join(direct, 'package.json'))) return direct;
    const pnpmDir = join(root, 'node_modules', '.pnpm');
    if (existsSync(pnpmDir)) {
      const prefix = `${pkgName.replace('/', '+')}@`;
      for (const entry of readdirSync(pnpmDir)) {
        if (entry.startsWith(prefix)) {
          const candidate = join(pnpmDir, entry, 'node_modules', ...parts);
          if (existsSync(join(candidate, 'package.json'))) return candidate;
        }
      }
    }
  }
  if (pkgName === '@memberjunction/ui-primitives-core') {
    for (const root of searchRoots()) {
      const direct = join(root, 'MJ', 'packages', 'UI', 'primitives-core');
      if (existsSync(join(direct, 'package.json'))) return direct;
    }
  }
  throw new Error(`[verify-dashboards-playwright] Unable to resolve package '${pkgName}'.`);
}

function resolvePlaywright() {
  const req = createRequire(import.meta.url);
  for (const pkgName of ['playwright', '@playwright/test', 'playwright-core']) {
    try {
      const dir = resolvePackageDir(pkgName);
      const mod = req(dir);
      if (mod?.chromium) return mod;
    } catch {
      // Try next candidate
    }
  }
  throw new Error('[verify-dashboards-playwright] Unable to resolve Playwright.');
}

function loadPackageFromDir(pkgName) {
  const dir = resolvePackageDir(pkgName);
  const req = createRequire(join(dir, 'package.json'));
  return req(dir);
}

async function resolveLinkerPlugin() {
  const dir = resolvePackageDir('@angular/compiler-cli');
  const linkerUrl = new URL(`file://${join(dir, 'bundles/linker/babel/index.js')}`).href;
  const mod = await import(linkerUrl);
  return mod.default ?? mod.createEs2015LinkerPlugin;
}

function contentTypeFor(filePath) {
  switch (extname(filePath).toLowerCase()) {
    case '.css':
      return 'text/css; charset=utf-8';
    case '.js':
      return 'application/javascript; charset=utf-8';
    case '.woff2':
      return 'font/woff2';
    case '.woff':
      return 'font/woff';
    case '.ttf':
      return 'font/ttf';
    case '.svg':
      return 'image/svg+xml';
    default:
      return 'application/octet-stream';
  }
}

function buildEntrySource(distDir) {
  const escalationJs = join(distDir, 'lib', 'components', 'escalation-console.component.js');
  const reciprocityJs = join(distDir, 'lib', 'components', 'reciprocity-scorecard.component.js');
  const telemetryJs = join(distDir, 'lib', 'components', 'ops-telemetry.component.js');
  const galleryJs = join(distDir, 'lib', 'components', 'report-gallery.component.js');
  const inboxJs = join(distDir, 'lib', 'components', 'pro-inbox.component.js');

  return `
import 'zone.js';
import '@angular/compiler';
import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, Component, ViewEncapsulation } from '@angular/core';
import { bootstrapApplication } from '@angular/platform-browser';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { Subject, of } from 'rxjs';
import { EntityInfo, Metadata, RunView, SetProductionStatus, UserInfo } from '@memberjunction/core';
import { UserInfoEngine } from '@memberjunction/core-entities';
import { NavigationService } from '@memberjunction/ng-shared';
import { ReferralsEngineBase } from '@mj-biz-apps/referrals-entities';
import { ReferralsEscalationConsoleComponent } from ${JSON.stringify(escalationJs)};
import { ReferralsReciprocityScorecardComponent } from ${JSON.stringify(reciprocityJs)};
import { ReferralsOpsTelemetryComponent } from ${JSON.stringify(telemetryJs)};
import { ReferralsReportGalleryComponent } from ${JSON.stringify(galleryJs)};
import { ReferralsProInboxComponent } from ${JSON.stringify(inboxJs)};

SetProductionStatus(false);

const USER_CLAIRE_ID = '10000000-0000-4000-8000-000000000001';
const PRO_CLAIRE_ID = '20000000-0000-4000-8000-000000000001';
const PRO_MARCO_ID = '20000000-0000-4000-8000-000000000002';
const PRO_ASTRID_ID = '20000000-0000-4000-8000-000000000003';
const PA_RAW_MILK_ID = '30000000-0000-4000-8000-000000000001';
const PA_PDO_ID = '30000000-0000-4000-8000-000000000002';
const PA_COLD_CHAIN_ID = '30000000-0000-4000-8000-000000000003';
const JUR_FR_ID = '40000000-0000-4000-8000-000000000001';
const JUR_CH_ID = '40000000-0000-4000-8000-000000000002';
const JUR_US_ID = '40000000-0000-4000-8000-000000000003';
const REQ_1_ID = '50000000-0000-4000-8000-000000000001';
const REQ_2_ID = '50000000-0000-4000-8000-000000000002';
const REQ_3_ID = '50000000-0000-4000-8000-000000000003';
const ASSIGN_1_ID = '60000000-0000-4000-8000-000000000001';
const ASSIGN_2_ID = '60000000-0000-4000-8000-000000000002';
const ASSIGN_3_ID = '60000000-0000-4000-8000-000000000003';
const ESC_1_ID = '70000000-0000-4000-8000-000000000001';
const ESC_2_ID = '70000000-0000-4000-8000-000000000002';

const now = Date.now();
const iso = (offsetMs) => new Date(now + offsetMs).toISOString();
const dayIso = (offsetDays) => new Date(now + offsetDays * 86400000).toISOString();

const currentUser = new UserInfo(undefined, {
  ID: USER_CLAIRE_ID,
  Name: 'Claire Dubois',
  Email: 'claire.dubois@morecheese.org',
  UserRoles: [{ Role: 'Administrator' }],
});

const mockEntities = [
  'MJ_BizApps_Referrals: Jurisdictions',
  'MJ_BizApps_Referrals: Practice Areas',
  'MJ_BizApps_Referrals: Referral Tiers',
  'MJ_BizApps_Referrals: Professional Profiles',
  'MJ_BizApps_Referrals: Referral Requests',
  'MJ_BizApps_Referrals: Referral Assignments',
  'MJ_BizApps_Referrals: Referral Escalations',
  'MJ_BizApps_Referrals: Reciprocity Snapshots',
  'MJ_BizApps_Referrals: Conflict Check Parties',
  'MJ_BizApps_Referrals: Referral Feedbacks',
  'MJ_BizApps_Referrals: Professional Practice Areas',
  'MJ_BizApps_Referrals: Professional Jurisdictions',
].map((name, idx) => {
  const info = new EntityInfo({
    ID: 'e-ref-' + idx,
    Name: name,
    SchemaName: '__mj_BizAppsReferrals',
  });
  Object.defineProperty(info, 'GetUserPermisions', {
    value: () => ({ CanRead: true, CanCreate: true, CanUpdate: true, CanDelete: false }),
  });
  return info;
});

const mockProvider = {
  CurrentUser: currentUser,
  Entities: mockEntities,
  EntityByName: (name) => mockEntities.find((e) => e.Name === name),
  GetEntityObject: async () => null,
  RunView: async (params) => resolveView(params),
  RunViews: async (paramsList) => (paramsList ?? []).map((p) => resolveView(p)),
};

Object.defineProperty(Metadata, 'Provider', {
  configurable: true,
  get: () => mockProvider,
});
Object.defineProperty(RunView, 'Provider', {
  configurable: true,
  get: () => mockProvider,
});

const userSettings = new Map([
  ['Referrals.ProInbox.Preferences', JSON.stringify({ StatusFilter: 'All' })],
]);
Object.defineProperty(UserInfoEngine, 'Instance', {
  configurable: true,
  get: () => ({
    GetSetting: (k) => userSettings.get(k) ?? null,
    SetSetting: async (k, v) => {
      userSettings.set(k, v);
    },
  }),
});

const practiceAreas = [
  { ID: PA_RAW_MILK_ID, Name: 'Raw-Milk Safety & HACCP', Code: 'RAW-MILK', Category: 'Food Safety & Compliance', IsActive: true },
  { ID: PA_PDO_ID, Name: 'PDO Terroir & Labeling', Code: 'PDO-LABEL', Category: 'Legal & Appellation', IsActive: true },
  { ID: PA_COLD_CHAIN_ID, Name: 'Cold-Chain Logistics', Code: 'COLD-CHAIN', Category: 'Supply Chain & Consulting', IsActive: true },
];

const jurisdictions = [
  { ID: JUR_FR_ID, Name: 'France — Nouvelle-Aquitaine', Code: 'FR-NA', CountryCode: 'FR', IsActive: true },
  { ID: JUR_CH_ID, Name: 'Switzerland — Gruyères', Code: 'CH-FR', CountryCode: 'CH', IsActive: true },
  { ID: JUR_US_ID, Name: 'United States — Wisconsin', Code: 'US-WI', CountryCode: 'US', IsActive: true },
];

const referralTiers = [
  { ID: '35000000-0000-4000-8000-000000000001', Name: 'Priority', Code: 'PRIORITY', DefaultSLAHours: 24 },
];

const engineMock = {
  Config: async () => {},
  PracticeAreas: practiceAreas,
  ActivePracticeAreas: practiceAreas,
  Jurisdictions: jurisdictions,
  ActiveJurisdictions: jurisdictions,
  ReferralTiers: referralTiers,
  ActiveReferralTiers: referralTiers,
  PracticeAreaById: (id) => practiceAreas.find((p) => p.ID === id),
  JurisdictionById: (id) => jurisdictions.find((j) => j.ID === id),
  ReferralTierById: (id) => referralTiers.find((t) => t.ID === id),
};
Object.defineProperty(ReferralsEngineBase, 'Instance', {
  configurable: true,
  get: () => engineMock,
});

const profiles = [
  {
    ID: PRO_CLAIRE_ID,
    UserID: USER_CLAIRE_ID,
    DisplayName: 'Claire Dubois',
    FirmName: 'Dubois Affinage Advisory',
    IsActive: true,
    VerificationStatus: 'Verified',
    AvailabilityStatus: 'Available',
    ReadinessScore: 96,
    ActiveReferralCount: 2,
    MaxConcurrentReferrals: 6,
    AverageRating: 4.9,
    TotalCompletedCount: 18,
    HourlyRateMin: 280,
    HourlyRateMax: 420,
    Save: async () => true,
  },
  {
    ID: PRO_MARCO_ID,
    UserID: '10000000-0000-4000-8000-000000000002',
    DisplayName: 'Marco Bellini',
    FirmName: 'Parma PDO Counsel',
    IsActive: true,
    VerificationStatus: 'Verified',
    AvailabilityStatus: 'Available',
    ReadinessScore: 91,
    ActiveReferralCount: 3,
    MaxConcurrentReferrals: 5,
    AverageRating: 4.8,
    TotalCompletedCount: 14,
    HourlyRateMin: 240,
    HourlyRateMax: 360,
    Save: async () => true,
  },
  {
    ID: PRO_ASTRID_ID,
    UserID: '10000000-0000-4000-8000-000000000003',
    DisplayName: 'Astrid Lindqvist',
    FirmName: 'Nordic Cold-Chain Lab',
    IsActive: true,
    VerificationStatus: 'Verified',
    AvailabilityStatus: 'Limited',
    ReadinessScore: 84,
    ActiveReferralCount: 4,
    MaxConcurrentReferrals: 5,
    AverageRating: 4.7,
    TotalCompletedCount: 11,
    HourlyRateMin: 220,
    HourlyRateMax: 340,
    Save: async () => true,
  },
];

const requests = [
  {
    ID: REQ_1_ID,
    RequestNumber: 'ICF-REF-2026-001',
    MatterTitle: 'Raw-Milk Comté Cave Listeria HACCP Audit',
    MatterSummary: 'Urgent pre-export microbiological audit for 3 mountain maturation caves in Franche-Comté.',
    SeekerName: 'Fromagerie Val-d’Or',
    PracticeAreaID: PA_RAW_MILK_ID,
    JurisdictionID: JUR_FR_ID,
    UrgencyLevel: 'Urgent',
    Status: 'Routed',
    CurrentCascadeStep: 1,
    SubmittedAt: dayIso(-2),
    CreatedAt: dayIso(-2),
  },
  {
    ID: REQ_2_ID,
    RequestNumber: 'ICF-REF-2026-002',
    MatterTitle: 'Gruyère AOP Cross-Border Trademark & Labeling Review',
    MatterSummary: 'Appellation compliance and customs documentation for Swiss-US specialty wheel shipments.',
    SeekerName: 'Alpage Guild Cooperative',
    PracticeAreaID: PA_PDO_ID,
    JurisdictionID: JUR_CH_ID,
    UrgencyLevel: 'High',
    Status: 'Accepted',
    CurrentCascadeStep: 2,
    SubmittedAt: dayIso(-5),
    CreatedAt: dayIso(-5),
  },
  {
    ID: REQ_3_ID,
    RequestNumber: 'ICF-REF-2026-003',
    MatterTitle: 'Transatlantic Refrigerated Container Telemetry Failure',
    MatterSummary: 'Cold-chain excursion root-cause assessment for Wisconsin artisan cheddar export.',
    SeekerName: 'Driftless Creamery',
    PracticeAreaID: PA_COLD_CHAIN_ID,
    JurisdictionID: JUR_US_ID,
    UrgencyLevel: 'Normal',
    Status: 'Exhausted',
    CurrentCascadeStep: 3,
    SubmittedAt: dayIso(-9),
    CreatedAt: dayIso(-9),
  },
];

const assignments = [
  {
    ID: ASSIGN_1_ID,
    ReferralRequestID: REQ_1_ID,
    ProfessionalProfileID: PRO_CLAIRE_ID,
    CascadeOrder: 1,
    Status: 'Offered',
    MatchScore: 94.5,
    ConflictStatus: 'Cleared',
    OfferedAt: iso(-3600000),
    SLADeadlineAt: iso(90 * 60000),
    RespondedAt: null,
  },
  {
    ID: ASSIGN_2_ID,
    ReferralRequestID: REQ_2_ID,
    ProfessionalProfileID: PRO_CLAIRE_ID,
    CascadeOrder: 2,
    Status: 'Accepted',
    MatchScore: 89.2,
    ConflictStatus: 'Cleared',
    OfferedAt: dayIso(-4),
    SLADeadlineAt: dayIso(-3),
    RespondedAt: dayIso(-4),
  },
  {
    ID: ASSIGN_3_ID,
    ReferralRequestID: REQ_3_ID,
    ProfessionalProfileID: PRO_CLAIRE_ID,
    CascadeOrder: 3,
    Status: 'ConflictRejected',
    MatchScore: 82.0,
    ConflictStatus: 'ConflictFound',
    OfferedAt: dayIso(-8),
    SLADeadlineAt: dayIso(-7),
    RespondedAt: dayIso(-8),
  },
];

const escalations = [
  {
    ID: ESC_1_ID,
    ReferralRequestID: REQ_1_ID,
    ReferralAssignmentID: ASSIGN_1_ID,
    EscalationLevel: 2,
    TriggerType: 'SLAWarning',
    Status: 'Open',
    RaisedAt: iso(-2400000),
    Notes: 'Primary HACCP specialist has 90 minutes remaining on Urgent SLA.',
    AdvisorRationaleJSON: JSON.stringify({
      Source: 'ReferralAIRationaleService',
      Summary: 'Recommend immediate SMS/email nudge to Claire Dubois; backup Marco Bellini cleared.',
      Rationale: 'MatchScore 94.5 with active French raw-milk accreditation and open capacity (2/6).',
      GeneratedAt: iso(-1800000),
    }),
  },
  {
    ID: ESC_2_ID,
    ReferralRequestID: REQ_3_ID,
    ReferralAssignmentID: ASSIGN_3_ID,
    EscalationLevel: 1,
    TriggerType: 'AllCandidatesExhausted',
    Status: 'Acknowledged',
    RaisedAt: dayIso(-1),
    Notes: 'All 3 US-WI cold-chain candidates either conflicted or at capacity.',
    AdvisorRationaleJSON: null,
  },
];

const conflictParties = [
  { ID: '80000000-0000-4000-8000-000000000001', ReferralRequestID: REQ_1_ID, PartyName: 'Jura Dairy Syndicate', PartyRole: 'AdverseParty' },
  { ID: '80000000-0000-4000-8000-000000000002', ReferralRequestID: REQ_1_ID, PartyName: 'Fromagerie Val-d’Or', PartyRole: 'Seeker' },
];

const feedbacks = [
  { ID: '85000000-0000-4000-8000-000000000001', ReferralAssignmentID: ASSIGN_2_ID, ReferralRequestID: REQ_2_ID, ProfessionalProfileID: PRO_CLAIRE_ID, Rating: 5, OutcomeStatus: 'Engaged' },
];

const proPracticeAreas = [
  { ID: '86000000-0000-4000-8000-000000000001', ProfessionalProfileID: PRO_CLAIRE_ID, PracticeAreaID: PA_RAW_MILK_ID },
  { ID: '86000000-0000-4000-8000-000000000002', ProfessionalProfileID: PRO_MARCO_ID, PracticeAreaID: PA_PDO_ID },
  { ID: '86000000-0000-4000-8000-000000000003', ProfessionalProfileID: PRO_ASTRID_ID, PracticeAreaID: PA_COLD_CHAIN_ID },
];

const proJurisdictions = [
  { ID: '87000000-0000-4000-8000-000000000001', ProfessionalProfileID: PRO_CLAIRE_ID, JurisdictionID: JUR_FR_ID, StandingStatus: 'GoodStanding' },
  { ID: '87000000-0000-4000-8000-000000000002', ProfessionalProfileID: PRO_MARCO_ID, JurisdictionID: JUR_CH_ID, StandingStatus: 'GoodStanding' },
  { ID: '87000000-0000-4000-8000-000000000003', ProfessionalProfileID: PRO_ASTRID_ID, JurisdictionID: JUR_US_ID, StandingStatus: 'GoodStanding' },
];

const reciprocitySnapshots = [
  {
    ID: '90000000-0000-4000-8000-000000000001',
    ProfessionalProfileID: PRO_CLAIRE_ID,
    ReferralsSent: 12,
    ReferralsReceived: 10,
    ReferralsAccepted: 9,
    ReferralsResolved: 8,
    AcceptanceRate: 0.9,
    MedianResponseHours: 2.4,
    SLABreachCount: 0,
    ReciprocityIndex: 1.2,
    AttributedFeeTotal: 14800,
  },
  {
    ID: '90000000-0000-4000-8000-000000000002',
    ProfessionalProfileID: PRO_MARCO_ID,
    ReferralsSent: 8,
    ReferralsReceived: 9,
    ReferralsAccepted: 7,
    ReferralsResolved: 6,
    AcceptanceRate: 0.778,
    MedianResponseHours: 4.1,
    SLABreachCount: 1,
    ReciprocityIndex: 0.889,
    AttributedFeeTotal: 9600,
  },
  {
    ID: '90000000-0000-4000-8000-000000000003',
    ProfessionalProfileID: PRO_ASTRID_ID,
    ReferralsSent: 4,
    ReferralsReceived: 7,
    ReferralsAccepted: 5,
    ReferralsResolved: 4,
    AcceptanceRate: 0.714,
    MedianResponseHours: null,
    SLABreachCount: 2,
    ReciprocityIndex: 0.571,
    AttributedFeeTotal: 6200,
  },
];

function resolveView(params) {
  const entity = params?.EntityName ?? '';
  const filter = String(params?.ExtraFilter ?? '');
  if (entity === 'MJ_BizApps_Referrals: Referral Escalations') {
    if (filter.includes('SLABreach')) {
      return { Success: true, Results: [escalations[0]], RowCount: 1, TotalRowCount: 1 };
    }
    return { Success: true, Results: escalations, RowCount: escalations.length, TotalRowCount: escalations.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Referral Requests') {
    if (filter.includes("Status = 'Exhausted'")) {
      return { Success: true, Results: [requests[2]], RowCount: 1, TotalRowCount: 1 };
    }
    if (filter.includes(REQ_1_ID) && !filter.includes('IN (')) {
      return { Success: true, Results: [requests[0]], RowCount: 1, TotalRowCount: 1 };
    }
    return { Success: true, Results: requests, RowCount: requests.length, TotalRowCount: requests.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Referral Assignments') {
    if (filter.includes("Status = 'Offered'")) {
      return { Success: true, Results: [assignments[0]], RowCount: 1, TotalRowCount: 1 };
    }
    return { Success: true, Results: assignments, RowCount: assignments.length, TotalRowCount: assignments.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Conflict Check Parties') {
    return { Success: true, Results: conflictParties, RowCount: conflictParties.length, TotalRowCount: conflictParties.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Reciprocity Snapshots') {
    return { Success: true, Results: reciprocitySnapshots, RowCount: reciprocitySnapshots.length, TotalRowCount: reciprocitySnapshots.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Professional Profiles') {
    if (filter.includes('MaxRows') || filter.includes(USER_CLAIRE_ID)) {
      return { Success: true, Results: [profiles[0]], RowCount: 1, TotalRowCount: 1 };
    }
    return { Success: true, Results: profiles, RowCount: profiles.length, TotalRowCount: profiles.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Referral Feedbacks') {
    return { Success: true, Results: feedbacks, RowCount: feedbacks.length, TotalRowCount: feedbacks.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Professional Practice Areas') {
    return { Success: true, Results: proPracticeAreas, RowCount: proPracticeAreas.length, TotalRowCount: proPracticeAreas.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Professional Jurisdictions') {
    return { Success: true, Results: proJurisdictions, RowCount: proJurisdictions.length, TotalRowCount: proJurisdictions.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Practice Areas') {
    return { Success: true, Results: practiceAreas, RowCount: practiceAreas.length, TotalRowCount: practiceAreas.length };
  }
  if (entity === 'MJ_BizApps_Referrals: Jurisdictions') {
    return { Success: true, Results: jurisdictions, RowCount: jurisdictions.length, TotalRowCount: jurisdictions.length };
  }
  return { Success: true, Results: [], RowCount: 0, TotalRowCount: 0 };
}

RunView.FromMetadataProvider = () => new RunView();
RunView.prototype.RunView = async function (params) {
  return resolveView(params);
};
RunView.prototype.RunViews = async function (paramsList) {
  return (paramsList ?? []).map((p) => resolveView(p));
};

@Component({
  selector: 'referrals-pw-harness',
  standalone: true,
  imports: [
    CommonModule,
    ReferralsEscalationConsoleComponent,
    ReferralsReciprocityScorecardComponent,
    ReferralsOpsTelemetryComponent,
    ReferralsReportGalleryComponent,
    ReferralsProInboxComponent,
  ],
  changeDetection: ChangeDetectionStrategy.Default,
  encapsulation: ViewEncapsulation.None,
  template: \`
    <div class="harness-shell">
      <nav class="harness-tabs" aria-label="Dashboard selector">
        <button type="button" [class.active]="tab === 'escalation-console'" (click)="tab = 'escalation-console'">Escalation Console</button>
        <button type="button" [class.active]="tab === 'reciprocity-scorecard'" (click)="tab = 'reciprocity-scorecard'">Reciprocity Scorecard</button>
        <button type="button" [class.active]="tab === 'ops-telemetry'" (click)="tab = 'ops-telemetry'">Ops Telemetry</button>
        <button type="button" [class.active]="tab === 'report-gallery'" (click)="tab = 'report-gallery'">Report Gallery</button>
        <button type="button" [class.active]="tab === 'pro-inbox'" (click)="tab = 'pro-inbox'">Pro Inbox</button>
      </nav>
      <main class="harness-stage" [attr.data-view]="tab">
        @switch (tab) {
          @case ('escalation-console') {
            <mj-referrals-escalation-console />
          }
          @case ('reciprocity-scorecard') {
            <mj-referrals-reciprocity-scorecard />
          }
          @case ('ops-telemetry') {
            <mj-referrals-ops-telemetry />
          }
          @case ('report-gallery') {
            <mj-referrals-report-gallery />
          }
          @case ('pro-inbox') {
            <mj-referrals-pro-inbox />
          }
        }
      </main>
    </div>
  \`,
})
class ReferralsPlaywrightHarnessComponent {
  tab = 'escalation-console';
}

bootstrapApplication(ReferralsPlaywrightHarnessComponent, {
  providers: [
    provideNoopAnimations(),
    {
      provide: NavigationService,
      useValue: {
        OpenEntityRecord: () => {},
        OpenNavItemByName: () => {},
        QueryParamChanged$: new Subject(),
        IsTabShowingResource: () => true,
        ObserveTabQueryParams: () => of({}),
      },
    },
  ],
}).catch((err) => {
  console.error('BOOTSTRAP_ERROR', err);
});
`;
}

async function buildBundle(distDir) {
  const esbuild = loadPackageFromDir('esbuild');
  const babel = loadPackageFromDir('@babel/core');
  const linkerPlugin = await resolveLinkerPlugin();

  const angularLinkerPlugin = {
    name: 'angular-linker',
    setup(build) {
      build.onLoad({ filter: /[\\/]@angular[\\/].*\.[cm]?js$|[\\/]@memberjunction[\\/].*\.[cm]?js$/ }, async (args) => {
        const source = await readFileSync(args.path, 'utf8');
        if (!source.includes('ngDeclare')) return null;
        const result = await babel.transformAsync(source, {
          filename: args.path,
          configFile: false,
          babelrc: false,
          compact: false,
          plugins: [linkerPlugin],
        });
        return result?.code ? { contents: result.code, loader: 'js' } : null;
      });
    },
  };

  const zoneJsSafeHasOwnPropPlugin = {
    name: 'zone-js-safe-has-own-prop',
    setup(build) {
      build.onLoad({ filter: /[\\/]zone\.js[\\/].*\.[cm]?js$/ }, async (args) => {
        const source = readFileSync(args.path, 'utf8');
        if (!source.includes('proto.hasOwnProperty(')) return null;
        return {
          contents: source.replace(/proto\.hasOwnProperty\(/g, 'Object.prototype.hasOwnProperty.call(proto, '),
          loader: 'js',
        };
      });
    },
  };

  const nodePaths = [
    join(REPO_ROOT, 'packages', 'Angular', 'node_modules'),
    join(REPO_ROOT, 'node_modules'),
    resolve(REPO_ROOT, '../../node_modules'),
    resolve(REPO_ROOT, '../../MJ/node_modules'),
  ];

  const out = await esbuild.build({
    stdin: {
      contents: buildEntrySource(distDir),
      resolveDir: join(REPO_ROOT, 'packages', 'Angular'),
      loader: 'js',
    },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'browser',
    target: 'es2022',
    nodePaths,
    plugins: [angularLinkerPlugin, zoneJsSafeHasOwnPropPlugin],
    logOverride: { 'empty-import-meta': 'silent' },
  });

  return out.outputFiles[0].text;
}

async function startServer(distDir) {
  const bundleJs = await buildBundle(distDir);
  const primitivesDir = resolvePackageDir('@memberjunction/ui-primitives-core');
  const faDir = resolvePackageDir('@fortawesome/fontawesome-free');

  const html = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>BizApps Referrals Dashboards Verification</title>
  <link rel="stylesheet" href="/vendor/fontawesome/css/all.min.css" />
  <link rel="stylesheet" href="/vendor/mj-primitives/tokens.css" />
  <link rel="stylesheet" href="/vendor/mj-primitives/primitives.css" />
  <style>
    *, *::before, *::after { box-sizing: border-box; }
    html, body {
      margin: 0;
      padding: 0;
      background: var(--mj-bg-page, #f8fafc);
      color: var(--mj-text-primary, #1e293b);
      font-family: var(--mj-font-family, -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif);
    }
    .harness-shell { min-height: 100vh; display: flex; flex-direction: column; }
    .harness-tabs {
      display: flex;
      gap: 8px;
      padding: 10px 16px;
      background: var(--mj-bg-surface, #ffffff);
      border-bottom: 1px solid var(--mj-border-default, #e2e8f0);
    }
    .harness-tabs button {
      padding: 6px 12px;
      border-radius: 6px;
      border: 1px solid var(--mj-border-default, #e2e8f0);
      background: var(--mj-bg-surface, #ffffff);
      color: var(--mj-text-secondary, #475569);
      font-size: 13px;
      font-weight: 600;
      cursor: pointer;
    }
    .harness-tabs button.active {
      background: var(--mj-brand-primary, #0284c7);
      color: var(--mj-brand-on-primary, #ffffff);
      border-color: var(--mj-brand-primary, #0284c7);
    }
    .harness-stage { flex: 1; display: block; }
  </style>
</head>
<body>
  <referrals-pw-harness></referrals-pw-harness>
  <script type="module" src="/app.js"></script>
</body>
</html>`;

  const server = http.createServer((req, res) => {
    const reqPath = (req.url || '/').split('?')[0];
    if (reqPath === '/' || reqPath === '/index.html') {
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      res.end(html);
      return;
    }
    if (reqPath === '/app.js') {
      res.writeHead(200, { 'content-type': 'application/javascript; charset=utf-8' });
      res.end(bundleJs);
      return;
    }
    if (reqPath.startsWith('/vendor/fontawesome/')) {
      const rel = reqPath.slice('/vendor/fontawesome/'.length);
      const target = resolve(faDir, rel);
      if (target.startsWith(faDir) && existsSync(target)) {
        res.writeHead(200, { 'content-type': contentTypeFor(target) });
        res.end(readFileSync(target));
        return;
      }
    }
    if (reqPath === '/vendor/mj-primitives/tokens.css' || reqPath === '/vendor/mj-primitives/primitives.css') {
      const fileName = reqPath.endsWith('tokens.css') ? 'tokens.css' : 'primitives.css';
      const target = join(primitivesDir, 'styles', fileName);
      if (existsSync(target)) {
        res.writeHead(200, { 'content-type': 'text/css; charset=utf-8' });
        res.end(readFileSync(target));
        return;
      }
    }
    res.writeHead(404);
    res.end('Not found');
  });

  await new Promise((resolveListen) => server.listen(0, '127.0.0.1', resolveListen));
  const addr = server.address();
  return {
    url: `http://127.0.0.1:${addr.port}/`,
    close: () => new Promise((resolveClose) => server.close(resolveClose)),
  };
}

async function measureView(page, viewName) {
  return page.evaluate((view) => {
    const docEl = document.documentElement;
    const bodyText = document.body?.innerText ?? '';
    const isVisible = (el) => {
      const st = window.getComputedStyle(el);
      return st.display !== 'none' && st.visibility !== 'hidden' && st.opacity !== '0';
    };

    const blankIcons = Array.from(document.querySelectorAll('i[class*="fa-"], mj-icon'))
      .filter((ic) => {
        if (!isVisible(ic)) return false;
        const r = ic.getBoundingClientRect();
        const isFa = typeof ic.className === 'string' && ic.className.includes('fa-');
        const bc = window.getComputedStyle(ic, '::before')?.content ?? '';
        return r.width <= 0 || r.height <= 0 || (isFa && (!bc || bc === 'none'));
      })
      .map((ic) => ic.className || ic.tagName);

    // Check for colored left-borders (border-left >= 2px and distinct from top border) or heavy outlines (>= 3px)
    const decorativeBorders = Array.from(
      document.querySelectorAll(
        'mj-card, mj-stat-tile, mj-row, mj-badge, .escalation-card, .kpi-card, .lead-item, .chart-panel, .table-card, .section-card, .advisor-card, .panel-card',
      ),
    )
      .filter((el) => {
        const st = window.getComputedStyle(el);
        const bl = Number.parseFloat(st.borderLeftWidth || '0');
        const bt = Number.parseFloat(st.borderTopWidth || '0');
        const ol = Number.parseFloat(st.outlineWidth || '0');
        const distinctColoredLeftBorder = bl >= 2 && (bl > bt + 0.5 || st.borderLeftColor !== st.borderTopColor);
        return bl >= 3 || ol >= 3 || distinctColoredLeftBorder;
      })
      .map((el) => ({
        tag: el.tagName,
        cls: typeof el.className === 'string' ? el.className : '',
        borderLeftWidth: window.getComputedStyle(el).borderLeftWidth,
        borderLeftColor: window.getComputedStyle(el).borderLeftColor,
        outlineWidth: window.getComputedStyle(el).outlineWidth,
      }));

    const stage = document.querySelector(`[data-view="${view}"]`);
    const stageRect = stage ? stage.getBoundingClientRect() : null;
    const kpiGrid = document.querySelector('.kpi-grid');
    const kpiGridRect = kpiGrid ? kpiGrid.getBoundingClientRect() : null;
    const kpiChildren = kpiGrid
      ? Array.from(kpiGrid.children).map((c) => {
          const r = c.getBoundingClientRect();
          return { x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height) };
        })
      : [];

    const pageHeader = document.querySelector('mj-page-header');
    const pageTitle = pageHeader ? pageHeader.textContent?.trim() ?? '' : '';

    return {
      view,
      scrollWidth: docEl.scrollWidth,
      clientWidth: docEl.clientWidth,
      overflow: docEl.scrollWidth > docEl.clientWidth,
      sheetWidth: stageRect ? Math.round(stageRect.width) : 0,
      sheetHeight: stageRect ? Math.round(stageRect.height) : 0,
      pageTitle: pageTitle.slice(0, 80),
      kpiGrid: kpiGridRect
        ? {
            x: Math.round(kpiGridRect.left),
            y: Math.round(kpiGridRect.top),
            w: Math.round(kpiGridRect.width),
            h: Math.round(kpiGridRect.height),
          }
        : null,
      kpiTileCount: kpiChildren.length,
      kpiChildren,
      mjSurfaceCount: document.querySelectorAll('mj-surface.mj-surface-bare.mj-surface-frameless').length,
      mjStatTileCount: document.querySelectorAll('mj-stat-tile').length,
      mjMetricCount: document.querySelectorAll('mj-metric').length,
      mjBadgeCount: document.querySelectorAll('mj-badge').length,
      mjRowCount: document.querySelectorAll('mj-row').length,
      mjCardCount: document.querySelectorAll('mj-card').length,
      blankIcons,
      decorativeBorders,
      hasRawMarkdownLeak: /(?:^|\n)\s*#{2,6}\s+\S|\*\*[^*\n]{2,80}\*\*/.test(bodyText),
    };
  }, viewName);
}

function compareReports(beforeReport, afterReport) {
  const diffs = [];
  for (const afterView of afterReport.views) {
    const beforeView = beforeReport.views.find((v) => v.view === afterView.view);
    if (!beforeView) {
      diffs.push(`${afterView.view}: missing from before report`);
      continue;
    }
    if (Math.abs(afterView.sheetWidth - beforeView.sheetWidth) > 2) {
      diffs.push(`${afterView.view}: sheetWidth drifted ${beforeView.sheetWidth} -> ${afterView.sheetWidth}`);
    }
    if (afterView.kpiTileCount !== beforeView.kpiTileCount) {
      diffs.push(`${afterView.view}: kpiTileCount changed ${beforeView.kpiTileCount} -> ${afterView.kpiTileCount}`);
    }
    if (beforeView.kpiGrid && afterView.kpiGrid) {
      if (Math.abs(afterView.kpiGrid.w - beforeView.kpiGrid.w) > 4) {
        diffs.push(`${afterView.view}: kpiGrid width drifted ${beforeView.kpiGrid.w} -> ${afterView.kpiGrid.w}`);
      }
      if (Math.abs(afterView.kpiGrid.x - beforeView.kpiGrid.x) > 4) {
        diffs.push(`${afterView.view}: kpiGrid x drifted ${beforeView.kpiGrid.x} -> ${afterView.kpiGrid.x}`);
      }
    }
    const count = Math.min(beforeView.kpiChildren.length, afterView.kpiChildren.length);
    for (let i = 0; i < count; i++) {
      const b = beforeView.kpiChildren[i];
      const a = afterView.kpiChildren[i];
      if (Math.abs(a.w - b.w) > 4) {
        diffs.push(`${afterView.view}: kpi[${i}] width drifted ${b.w} -> ${a.w}`);
      }
      if (Math.abs(a.x - b.x) > 4) {
        diffs.push(`${afterView.view}: kpi[${i}] x drifted ${b.x} -> ${a.x}`);
      }
    }
  }
  return diffs;
}

const opts = parseArgs(process.argv.slice(2));
mkdirSync(opts.outDir, { recursive: true });

const server = await startServer(opts.distDir);
const { chromium } = resolvePlaywright();
const pageErrors = [];
const consoleErrors = [];
const httpErrors = [];

const browser = await chromium.launch({ headless: true, timeout: 30_000 });
try {
  const context = await browser.newContext({ viewport: { width: 1440, height: 900 } });
  const page = await context.newPage();
  page.on('pageerror', (err) => {
    console.error('[pw pageerror]', err);
    pageErrors.push(String(err));
  });
  page.on('console', (msg) => {
    if (msg.type() === 'error') {
      console.error('[pw console.error]', msg.text());
      consoleErrors.push(msg.text());
    }
  });
  page.on('response', (res) => {
    if (res.status() >= 400) httpErrors.push(`${res.status()} ${res.url()}`);
  });

  await page.goto(server.url, { waitUntil: 'networkidle', timeout: 30_000 });

  const viewsSpec = [
    { label: 'Escalation Console', viewKey: 'escalation-console', waitSel: 'mj-referrals-escalation-console .kpi-grid' },
    { label: 'Reciprocity Scorecard', viewKey: 'reciprocity-scorecard', waitSel: 'mj-referrals-reciprocity-scorecard .rate-bar-track' },
    { label: 'Ops Telemetry', viewKey: 'ops-telemetry', waitSel: 'mj-referrals-ops-telemetry .kpi-grid' },
    { label: 'Report Gallery', viewKey: 'report-gallery', waitSel: 'mj-referrals-report-gallery .kpi-grid' },
    { label: 'Pro Inbox', viewKey: 'pro-inbox', waitSel: 'mj-referrals-pro-inbox .lead-item' },
  ];

  const views = [];
  for (const spec of viewsSpec) {
    await page.getByRole('button', { name: spec.label, exact: true }).click();
    await page.waitForSelector(spec.waitSel, { timeout: 15_000 });
    await page.waitForTimeout(350);

    const metrics = await measureView(page, spec.viewKey);
    const shotPath = join(opts.outDir, `${spec.viewKey}-${opts.mode}.png`);
    const png = await page.screenshot({ fullPage: true, path: shotPath });
    views.push({
      ...metrics,
      screenshotPath: shotPath,
      screenshotBytes: png.length,
      screenshotSha256: createHash('sha256').update(png).digest('hex'),
    });
  }

  const report = {
    mode: opts.mode,
    distDir: opts.distDir,
    pageErrors,
    consoleErrors,
    httpErrors,
    views,
  };

  if (opts.compareReport) {
    const beforeReport = JSON.parse(readFileSync(opts.compareReport, 'utf8'));
    report.comparisonDiffs = compareReports(beforeReport, report);
  }

  if (opts.reportPath) {
    writeFileSync(opts.reportPath, `${JSON.stringify(report, null, 2)}\n`);
  }

  console.log(JSON.stringify(report, null, 2));

  const afterFailures =
    opts.mode === 'after'
      ? views.some((v) => {
          if (v.mjSurfaceCount === 0 || v.decorativeBorders.length > 0) return true;
          if (v.view === 'escalation-console') return v.mjStatTileCount < 3 || v.mjCardCount < 1 || v.mjBadgeCount < 1;
          if (v.view === 'reciprocity-scorecard') return v.mjStatTileCount < 4 || v.mjCardCount < 1 || v.mjRowCount < 3 || v.mjMetricCount < 15 || v.mjBadgeCount < 3;
          if (v.view === 'ops-telemetry') return v.mjStatTileCount < 7 || v.mjCardCount < 2 || v.mjBadgeCount < 2;
          if (v.view === 'report-gallery') return v.mjStatTileCount < 5 || v.mjCardCount < 4 || v.mjBadgeCount < 2;
          if (v.view === 'pro-inbox') return v.mjCardCount < 2 || v.mjRowCount < 3 || v.mjBadgeCount < 3;
          return false;
        })
      : false;

  const failed =
    pageErrors.length > 0 ||
    consoleErrors.length > 0 ||
    httpErrors.length > 0 ||
    views.some((v) => v.overflow || v.blankIcons.length > 0 || v.hasRawMarkdownLeak || v.sheetHeight === 0 || v.decorativeBorders.length > 0) ||
    afterFailures ||
    (report.comparisonDiffs && report.comparisonDiffs.length > 0);

  if (failed) {
    process.exitCode = 1;
  }
} finally {
  await browser.close();
  await server.close();
}
