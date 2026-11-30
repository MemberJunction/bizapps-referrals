/**
 * Browser Playwright verification entry for the 5 S6 primitives-upgraded
 * BizApps Referrals dashboard & workbench components.
 *
 * Bundled on-demand from `dist/lib/components/*.component.js` by
 * `verify-primitives-playwright.mjs` with the Angular linker so Playwright
 * Chromium verifies the exact compiled Angular Ivy components with zero
 * live DB dependency.
 */
import 'zone.js';
import { provideZoneChangeDetection } from '@angular/core';
import { createCustomElement } from '@angular/elements';
import { createApplication } from '@angular/platform-browser';
import { EMPTY } from 'rxjs';
import {
  IMetadataProvider,
  IRunViewProvider,
  Metadata,
  RunView,
  RunViewParams,
  RunViewResult,
  UserInfo,
} from '@memberjunction/core';
import { NavigationService } from '@memberjunction/ng-shared';
import { ReferralsEscalationConsoleComponent } from '../dist/lib/components/escalation-console.component.js';
import { ReferralsOpsTelemetryComponent } from '../dist/lib/components/ops-telemetry.component.js';
import { ReferralsProInboxComponent } from '../dist/lib/components/pro-inbox.component.js';
import { ReferralsReciprocityScorecardComponent } from '../dist/lib/components/reciprocity-scorecard.component.js';
import { ReferralsReportGalleryComponent } from '../dist/lib/components/report-gallery.component.js';

interface EntityPermissionStub {
  CanRead: boolean;
  CanCreate: boolean;
  CanUpdate: boolean;
  CanDelete: boolean;
}

interface EntityInfoStub {
  Name: string;
  GetUserPermisions: (_user?: UserInfo) => EntityPermissionStub;
}

type EntityRow = Record<string, string | number | boolean | Date | null>;

const CLAIRE_ID = '50000000-0000-4000-8000-000000000001';
const CLAIRE_PRO_ID = '40000000-0000-4000-8000-000000000001';
const BIANCA_PRO_ID = '40000000-0000-4000-8000-000000000002';
const MARCO_PRO_ID = '40000000-0000-4000-8000-000000000003';
const ASTRID_PRO_ID = '40000000-0000-4000-8000-000000000004';
const HARUTO_PRO_ID = '40000000-0000-4000-8000-000000000005';
const HENRI_PRO_ID = '40000000-0000-4000-8000-000000000006';

const PA_RAW_MILK = '10000000-0000-4000-8000-000000000001';
const PA_COLD_CHAIN = '10000000-0000-4000-8000-000000000002';
const PA_PDO_LAW = '10000000-0000-4000-8000-000000000003';
const PA_DAIRY_LAB = '10000000-0000-4000-8000-000000000004';
const PA_DISTRIBUTOR = '10000000-0000-4000-8000-000000000005';

const JUR_FR = '20000000-0000-4000-8000-000000000001';
const JUR_IT = '20000000-0000-4000-8000-000000000002';
const JUR_CH = '20000000-0000-4000-8000-000000000003';
const JUR_WI = '20000000-0000-4000-8000-000000000004';

const REQ_1 = '60000000-0000-4000-8000-000000000001';
const REQ_2 = '60000000-0000-4000-8000-000000000002';
const REQ_3 = '60000000-0000-4000-8000-000000000003';
const REQ_4 = '60000000-0000-4000-8000-000000000004';
const REQ_5 = '60000000-0000-4000-8000-000000000005';
const REQ_6 = '60000000-0000-4000-8000-000000000006';

const nowMs = Date.now();
const hoursFromNow = (h: number): Date => new Date(nowMs + h * 3600_000);
const hoursAgo = (h: number): Date => new Date(nowMs - h * 3600_000);

function currentQuarterStart(): Date {
  const now = new Date();
  const qMonth = Math.floor(now.getUTCMonth() / 3) * 3;
  return new Date(Date.UTC(now.getUTCFullYear(), qMonth, 1, 0, 0, 0, 0));
}

function buildIcfFixtures(): Record<string, EntityRow[]> {
  const qStart = currentQuarterStart();
  return {
    'MJ_BizApps_Referrals: Practice Areas': [
      { ID: PA_RAW_MILK, Code: 'ICF_RAW_MILK_EXPORT', Name: 'Raw-Milk Export & Customs Compliance', Category: 'Artisan Dairy & Trade', IsActive: true },
      { ID: PA_COLD_CHAIN, Code: 'ICF_COLD_CHAIN', Name: 'Cold-Chain Freight & Cave Logistics', Category: 'Artisan Dairy & Trade', IsActive: true },
      { ID: PA_PDO_LAW, Code: 'ICF_PDO_LAW', Name: 'PDO / AOP Geographical Indication Law', Category: 'Artisan Dairy & Trade', IsActive: true },
      { ID: PA_DAIRY_LAB, Code: 'ICF_DAIRY_LAB', Name: 'Dairy Microbiology & Starter-Culture Labs', Category: 'Artisan Dairy & Trade', IsActive: true },
      { ID: PA_DISTRIBUTOR, Code: 'ICF_DISTRIBUTOR', Name: 'Specialty Cheese Distributor Placement', Category: 'Artisan Dairy & Trade', IsActive: true },
    ],
    'MJ_BizApps_Referrals: Jurisdictions': [
      { ID: JUR_FR, Code: 'EU-FR', Name: 'France (INAO / AOP)', IsActive: true },
      { ID: JUR_IT, Code: 'EU-IT', Name: 'Italy (DOP Consortium)', IsActive: true },
      { ID: JUR_CH, Code: 'CH-FED', Name: 'Switzerland (AOC / FOAG)', IsActive: true },
      { ID: JUR_WI, Code: 'US-WI', Name: 'Wisconsin (DATCP)', IsActive: true },
    ],
    'MJ_BizApps_Referrals: Referral Tiers': [
      { ID: '30000000-0000-4000-8000-000000000001', Code: 'PRIORITY', Name: 'Priority Concierge', IsActive: true },
    ],
    'MJ_BizApps_Referrals: Professional Profiles': [
      {
        ID: CLAIRE_PRO_ID,
        UserID: CLAIRE_ID,
        DisplayName: 'Claire Dubois',
        FirmName: 'Dubois Affinage & Export Advisory',
        AvailabilityStatus: 'Available',
        VerificationStatus: 'Verified',
        ReadinessScore: 94,
        ActiveReferralCount: 2,
        MaxConcurrentReferrals: 8,
        TotalAcceptedCount: 17,
        TotalCompletedCount: 16,
        IsActive: true,
      },
      {
        ID: ASTRID_PRO_ID,
        UserID: '50000000-0000-4000-8000-000000000004',
        DisplayName: 'Astrid Lindqvist',
        FirmName: 'Nordic Dairy Regulatory Partners',
        AvailabilityStatus: 'Available',
        VerificationStatus: 'Verified',
        ReadinessScore: 94,
        ActiveReferralCount: 1,
        MaxConcurrentReferrals: 6,
        TotalAcceptedCount: 11,
        TotalCompletedCount: 11,
        IsActive: true,
      },
      {
        ID: BIANCA_PRO_ID,
        UserID: '50000000-0000-4000-8000-000000000002',
        DisplayName: 'Bianca Fonseca',
        FirmName: 'Iberian Cold-Chain Counsel',
        AvailabilityStatus: 'Available',
        VerificationStatus: 'Verified',
        ReadinessScore: 94,
        ActiveReferralCount: 2,
        MaxConcurrentReferrals: 6,
        TotalAcceptedCount: 14,
        TotalCompletedCount: 13,
        IsActive: true,
      },
      {
        ID: MARCO_PRO_ID,
        UserID: '50000000-0000-4000-8000-000000000003',
        DisplayName: 'Marco Bellini',
        FirmName: 'Bellini DOP Consortium Practice',
        AvailabilityStatus: 'Available',
        VerificationStatus: 'Verified',
        ReadinessScore: 94,
        ActiveReferralCount: 2,
        MaxConcurrentReferrals: 6,
        TotalAcceptedCount: 12,
        TotalCompletedCount: 12,
        IsActive: true,
      },
      {
        ID: HARUTO_PRO_ID,
        UserID: '50000000-0000-4000-8000-000000000005',
        DisplayName: 'Haruto Yamamoto',
        FirmName: 'Hokkaido Dairy Testing Group',
        AvailabilityStatus: 'Available',
        VerificationStatus: 'Verified',
        ReadinessScore: 78,
        ActiveReferralCount: 1,
        MaxConcurrentReferrals: 5,
        TotalAcceptedCount: 10,
        TotalCompletedCount: 10,
        IsActive: true,
      },
      {
        ID: HENRI_PRO_ID,
        UserID: '50000000-0000-4000-8000-000000000006',
        DisplayName: 'Henri Moreau',
        FirmName: 'Jura Cave Logistics Advisory',
        AvailabilityStatus: 'Limited',
        VerificationStatus: 'Verified',
        ReadinessScore: 42,
        ActiveReferralCount: 3,
        MaxConcurrentReferrals: 4,
        TotalAcceptedCount: 8,
        TotalCompletedCount: 8,
        IsActive: true,
      },
    ],
    'MJ_BizApps_Referrals: Professional Practice Areas': [
      { ProfessionalProfileID: CLAIRE_PRO_ID, PracticeAreaID: PA_RAW_MILK },
      { ProfessionalProfileID: CLAIRE_PRO_ID, PracticeAreaID: PA_COLD_CHAIN },
      { ProfessionalProfileID: ASTRID_PRO_ID, PracticeAreaID: PA_RAW_MILK },
      { ProfessionalProfileID: BIANCA_PRO_ID, PracticeAreaID: PA_COLD_CHAIN },
      { ProfessionalProfileID: MARCO_PRO_ID, PracticeAreaID: PA_PDO_LAW },
      { ProfessionalProfileID: HARUTO_PRO_ID, PracticeAreaID: PA_DAIRY_LAB },
      { ProfessionalProfileID: HENRI_PRO_ID, PracticeAreaID: PA_DISTRIBUTOR },
    ],
    'MJ_BizApps_Referrals: Professional Jurisdictions': [
      { ProfessionalProfileID: CLAIRE_PRO_ID, JurisdictionID: JUR_FR, StandingStatus: 'GoodStanding' },
      { ProfessionalProfileID: ASTRID_PRO_ID, JurisdictionID: JUR_CH, StandingStatus: 'GoodStanding' },
      { ProfessionalProfileID: BIANCA_PRO_ID, JurisdictionID: JUR_FR, StandingStatus: 'GoodStanding' },
      { ProfessionalProfileID: MARCO_PRO_ID, JurisdictionID: JUR_IT, StandingStatus: 'GoodStanding' },
      { ProfessionalProfileID: HARUTO_PRO_ID, JurisdictionID: JUR_WI, StandingStatus: 'GoodStanding' },
      { ProfessionalProfileID: HENRI_PRO_ID, JurisdictionID: JUR_CH, StandingStatus: 'GoodStanding' },
    ],
    'MJ_BizApps_Referrals: Referral Requests': [
      {
        ID: REQ_1,
        RequestNumber: 'ICF-REF-2026-001',
        MatterTitle: 'Urgent US Customs Hold on 24-Month Aged Comté Raw-Milk Lot',
        MatterSummary: 'Port of Newark customs requested supplemental 60-day raw-milk aging verification and veterinary export attestation for a 1.8-ton Alpine Comté holiday allocation.',
        SeekerName: 'Lucia Ferretti',
        PracticeAreaID: PA_RAW_MILK,
        JurisdictionID: JUR_FR,
        Status: 'Routed',
        CurrentCascadeStep: 1,
        SubmittedAt: hoursAgo(6),
      },
      {
        ID: REQ_2,
        RequestNumber: 'ICF-REF-2026-002',
        MatterTitle: 'Chilled Container Temperature Excursion Audit — Roquefort Lot',
        MatterSummary: 'Independent cold-chain compliance attestation and insurer documentation for transatlantic reefer shipment.',
        SeekerName: 'Jean-Luc Mercier',
        PracticeAreaID: PA_COLD_CHAIN,
        JurisdictionID: JUR_FR,
        Status: 'Accepted',
        CurrentCascadeStep: 1,
        SubmittedAt: hoursAgo(36),
      },
      {
        ID: REQ_3,
        RequestNumber: 'ICF-REF-2026-003',
        MatterTitle: 'Parmigiano Reggiano PDO Trademark Opposition Filing',
        MatterSummary: 'European geographical indication enforcement review against unauthorized private-label packaging.',
        SeekerName: 'Elena Rossi',
        PracticeAreaID: PA_PDO_LAW,
        JurisdictionID: JUR_IT,
        Status: 'Completed',
        CurrentCascadeStep: 1,
        SubmittedAt: hoursAgo(96),
      },
      {
        ID: REQ_4,
        RequestNumber: 'ICF-REF-2026-004',
        MatterTitle: 'Wisconsin Raw-Milk Starter Culture ISO-17025 Validation',
        MatterSummary: 'Pre-export laboratory validation for artisan washed-rind cave cultures.',
        SeekerName: 'Marcus Vance',
        PracticeAreaID: PA_DAIRY_LAB,
        JurisdictionID: JUR_WI,
        Status: 'Completed',
        CurrentCascadeStep: 1,
        SubmittedAt: hoursAgo(120),
      },
      {
        ID: REQ_5,
        RequestNumber: 'ICF-REF-2026-005',
        MatterTitle: 'Swiss Gruyère AOP Specialty Distributor Agreement Review',
        MatterSummary: 'Regional exclusivity and cold-storage SLA schedules for Northeast US distribution.',
        SeekerName: 'Sophie Laurent',
        PracticeAreaID: PA_DISTRIBUTOR,
        JurisdictionID: JUR_CH,
        Status: 'Accepted',
        CurrentCascadeStep: 2,
        SubmittedAt: hoursAgo(48),
      },
      {
        ID: REQ_6,
        RequestNumber: 'ICF-REF-2026-006',
        MatterTitle: 'Cross-Border Raw-Milk Labeling & AOP Dual-Certification Review',
        MatterSummary: 'Cascade #1 conflict-rejected by Marco Bellini (Laiterie Jura Holding); auto-cascaded to Claire Dubois.',
        SeekerName: 'Beatrice Keller',
        PracticeAreaID: PA_RAW_MILK,
        JurisdictionID: JUR_CH,
        Status: 'Routed',
        CurrentCascadeStep: 2,
        SubmittedAt: hoursAgo(12),
      },
    ],
    'MJ_BizApps_Referrals: Referral Assignments': [
      {
        ID: '70000000-0000-4000-8000-000000000001',
        ReferralRequestID: REQ_1,
        ProfessionalProfileID: CLAIRE_PRO_ID,
        CascadeOrder: 1,
        Status: 'Offered',
        MatchScore: 96.4,
        ConflictStatus: 'Cleared',
        OfferedAt: hoursAgo(2),
        SLADeadlineAt: hoursFromNow(4),
      },
      {
        ID: '70000000-0000-4000-8000-000000000002',
        ReferralRequestID: REQ_6,
        ProfessionalProfileID: CLAIRE_PRO_ID,
        CascadeOrder: 2,
        Status: 'Offered',
        MatchScore: 94.0,
        ConflictStatus: 'Cleared',
        OfferedAt: hoursAgo(1),
        SLADeadlineAt: hoursFromNow(6),
      },
      {
        ID: '70000000-0000-4000-8000-000000000003',
        ReferralRequestID: REQ_6,
        ProfessionalProfileID: MARCO_PRO_ID,
        CascadeOrder: 1,
        Status: 'ConflictRejected',
        MatchScore: 91.5,
        ConflictStatus: 'AdverseMatch',
        OfferedAt: hoursAgo(5),
        RespondedAt: hoursAgo(4),
      },
      {
        ID: '70000000-0000-4000-8000-000000000004',
        ReferralRequestID: REQ_2,
        ProfessionalProfileID: BIANCA_PRO_ID,
        CascadeOrder: 1,
        Status: 'Accepted',
        MatchScore: 95.0,
        ConflictStatus: 'Cleared',
        OfferedAt: hoursAgo(30),
        RespondedAt: hoursAgo(28),
      },
      {
        ID: '70000000-0000-4000-8000-000000000005',
        ReferralRequestID: REQ_3,
        ProfessionalProfileID: MARCO_PRO_ID,
        CascadeOrder: 1,
        Status: 'Accepted',
        MatchScore: 97.0,
        ConflictStatus: 'Cleared',
        OfferedAt: hoursAgo(90),
        RespondedAt: hoursAgo(87),
      },
      {
        ID: '70000000-0000-4000-8000-000000000006',
        ReferralRequestID: REQ_4,
        ProfessionalProfileID: HARUTO_PRO_ID,
        CascadeOrder: 1,
        Status: 'Accepted',
        MatchScore: 92.0,
        ConflictStatus: 'Cleared',
        OfferedAt: hoursAgo(118),
        RespondedAt: hoursAgo(115),
      },
    ],
    'MJ_BizApps_Referrals: Conflict Check Parties': [
      {
        ID: '80000000-0000-4000-8000-000000000001',
        ReferralRequestID: REQ_1,
        PartyName: 'Alpine Bulk Importers LLC',
        PartyRole: 'Adverse',
      },
      {
        ID: '80000000-0000-4000-8000-000000000002',
        ReferralRequestID: REQ_6,
        PartyName: 'Laiterie Jura Holding SA',
        PartyRole: 'Adverse',
      },
    ],
    'MJ_BizApps_Referrals: Referral Escalations': [
      {
        ID: '90000000-0000-4000-8000-000000000001',
        ReferralRequestID: REQ_6,
        ReferralAssignmentID: '70000000-0000-4000-8000-000000000002',
        EscalationLevel: 2,
        TriggerType: 'SLABreach',
        Status: 'Acknowledged',
        RecommendedAction: 'AdvanceCascade',
        Notes: 'Cascade #1 conflict-rejected by Marco Bellini (Laiterie Jura Holding); auto-cascaded to Claire Dubois and acknowledged by ICF Ops.',
        RaisedAt: hoursAgo(2),
        AcknowledgedAt: hoursAgo(1),
        ResolvedAt: null,
        AIRationaleJSON: JSON.stringify({
          Source: 'AI',
          Summary: 'Monitor Claire Dubois Cascade #2 SLA window (5h 53m remaining) and prepare EU-FR/CH-FED backup.',
          Rationale: 'High semantic fit (94.0) with cleared conflict screening.',
          GeneratedAt: new Date(nowMs).toISOString(),
        }),
      },
      {
        ID: '90000000-0000-4000-8000-000000000002',
        ReferralRequestID: REQ_1,
        ReferralAssignmentID: '70000000-0000-4000-8000-000000000001',
        EscalationLevel: 1,
        TriggerType: 'SLAWarning',
        Status: 'Open',
        RecommendedAction: 'NotifySpecialist',
        Notes: 'Urgent Priority Concierge customs hold passed 60% of 8h SLA window; awaiting specialist acceptance.',
        RaisedAt: hoursAgo(1),
        AcknowledgedAt: null,
        ResolvedAt: null,
        AIRationaleJSON: JSON.stringify({
          Source: 'AI',
          Summary: 'Send SLA reminder to Claire Dubois; Port of Newark customs hold expires inside current window.',
          Rationale: 'Primary match score 96.4 with cleared adverse check.',
          GeneratedAt: new Date(nowMs).toISOString(),
        }),
      },
    ],
    'MJ_BizApps_Referrals: Referral Feedbacks': [
      { ID: 'a0000000-0000-4000-8000-000000000001', ReferralRequestID: REQ_3, Rating: 5 },
      { ID: 'a0000000-0000-4000-8000-000000000002', ReferralRequestID: REQ_4, Rating: 5 },
    ],
    'MJ_BizApps_Referrals: Reciprocity Snapshots': [
      {
        ID: 'b0000000-0000-4000-8000-000000000001',
        ProfessionalProfileID: ASTRID_PRO_ID,
        PeriodStart: qStart,
        ReferralsSent: 13,
        ReferralsReceived: 12,
        ReferralsAccepted: 11,
        ReferralsResolved: 11,
        AcceptanceRate: 0.917,
        MedianResponseHours: 6.0,
        SLABreachCount: 0,
        ReciprocityIndex: 1.31,
        AttributedFeeTotal: 26700,
      },
      {
        ID: 'b0000000-0000-4000-8000-000000000002',
        ProfessionalProfileID: CLAIRE_PRO_ID,
        PeriodStart: qStart,
        ReferralsSent: 14,
        ReferralsReceived: 18,
        ReferralsAccepted: 17,
        ReferralsResolved: 16,
        AcceptanceRate: 0.944,
        MedianResponseHours: 2.4,
        SLABreachCount: 0,
        ReciprocityIndex: 1.285,
        AttributedFeeTotal: 38400,
      },
      {
        ID: 'b0000000-0000-4000-8000-000000000003',
        ProfessionalProfileID: BIANCA_PRO_ID,
        PeriodStart: qStart,
        ReferralsSent: 11,
        ReferralsReceived: 15,
        ReferralsAccepted: 14,
        ReferralsResolved: 13,
        AcceptanceRate: 0.933,
        MedianResponseHours: 3.1,
        SLABreachCount: 0,
        ReciprocityIndex: 1.142,
        AttributedFeeTotal: 29500,
      },
      {
        ID: 'b0000000-0000-4000-8000-000000000004',
        ProfessionalProfileID: MARCO_PRO_ID,
        PeriodStart: qStart,
        ReferralsSent: 12,
        ReferralsReceived: 14,
        ReferralsAccepted: 12,
        ReferralsResolved: 12,
        AcceptanceRate: 0.857,
        MedianResponseHours: 4.2,
        SLABreachCount: 1,
        ReciprocityIndex: 1.071,
        AttributedFeeTotal: 44200,
      },
      {
        ID: 'b0000000-0000-4000-8000-000000000005',
        ProfessionalProfileID: HARUTO_PRO_ID,
        PeriodStart: qStart,
        ReferralsSent: 8,
        ReferralsReceived: 11,
        ReferralsAccepted: 10,
        ReferralsResolved: 10,
        AcceptanceRate: 0.909,
        MedianResponseHours: 5.5,
        SLABreachCount: 0,
        ReciprocityIndex: 0.955,
        AttributedFeeTotal: 21800,
      },
      {
        ID: 'b0000000-0000-4000-8000-000000000006',
        ProfessionalProfileID: HENRI_PRO_ID,
        PeriodStart: qStart,
        ReferralsSent: 6,
        ReferralsReceived: 9,
        ReferralsAccepted: 8,
        ReferralsResolved: 8,
        AcceptanceRate: 0.889,
        MedianResponseHours: 3.8,
        SLABreachCount: 1,
        ReciprocityIndex: 0.84,
        AttributedFeeTotal: 18900,
      },
    ],
  };
}

function queryEntityRows(fixtures: Record<string, EntityRow[]>, params: RunViewParams): RunViewResult<EntityRow> {
  const allRows = fixtures[params.EntityName ?? ''] ?? [];
  const filter = params.ExtraFilter ?? '';

  if (params.EntityName === 'MJ_BizApps_Referrals: Referral Escalations') {
    if (filter.includes("TriggerType = 'SLABreach'")) {
      return { Success: true, Results: allRows.filter((r) => r['TriggerType'] === 'SLABreach'), ErrorMessage: '' } as RunViewResult<EntityRow>;
    }
    if (filter.includes("Status = 'Open' OR Status = 'Acknowledged'")) {
      return {
        Success: true,
        Results: allRows.filter((r) => r['Status'] === 'Open' || r['Status'] === 'Acknowledged'),
        ErrorMessage: '',
      } as RunViewResult<EntityRow>;
    }
  }
  if (params.EntityName === 'MJ_BizApps_Referrals: Referral Requests' && filter.includes("Status = 'Exhausted'")) {
    return { Success: true, Results: allRows.filter((r) => r['Status'] === 'Exhausted'), ErrorMessage: '' } as RunViewResult<EntityRow>;
  }
  if (params.EntityName === 'MJ_BizApps_Referrals: Referral Assignments' && filter.includes("Status = 'Offered'")) {
    return { Success: true, Results: allRows.filter((r) => r['Status'] === 'Offered'), ErrorMessage: '' } as RunViewResult<EntityRow>;
  }
  if (params.EntityName === 'MJ_BizApps_Referrals: Professional Profiles' && filter.includes('UserID =')) {
    return { Success: true, Results: allRows.filter((r) => r['UserID'] === CLAIRE_ID), ErrorMessage: '' } as RunViewResult<EntityRow>;
  }
  return { Success: true, Results: allRows, ErrorMessage: '' } as RunViewResult<EntityRow>;
}

function installMockProvider(): void {
  const fixtures = buildIcfFixtures();
  const entityNames = Object.keys(fixtures);
  const currentUser = {
    ID: CLAIRE_ID,
    Name: 'Claire Dubois',
    Email: 'claire.dubois@morecheese.org',
    UserRoles: [{ Role: 'Association Admin' }, { Role: 'Member' }],
  } as UserInfo;

  const entities: EntityInfoStub[] = entityNames.map((name) => ({
    Name: name,
    GetUserPermisions: () => ({ CanRead: true, CanCreate: true, CanUpdate: true, CanDelete: false }),
  }));

  const provider = {
    CurrentUser: currentUser,
    Entities: entities,
    EntityByName: (name: string) => entities.find((e) => e.Name === name),
    RunView: async (params: RunViewParams): Promise<RunViewResult<EntityRow>> => queryEntityRows(fixtures, params),
    RunViews: async (paramsList: RunViewParams[]): Promise<RunViewResult<EntityRow>[]> =>
      paramsList.map((params) => queryEntityRows(fixtures, params)),
  };

  Metadata.Provider = provider as IMetadataProvider;
  RunView.Provider = provider as IRunViewProvider;
}

const COMPONENT_TAGS = {
  'ops-telemetry': { tag: 'mj-referrals-ops-telemetry', ctor: ReferralsOpsTelemetryComponent },
  'pro-inbox': { tag: 'mj-referrals-pro-inbox', ctor: ReferralsProInboxComponent },
  'escalation-console': { tag: 'mj-referrals-escalation-console', ctor: ReferralsEscalationConsoleComponent },
  'reciprocity-scorecard': { tag: 'mj-referrals-reciprocity-scorecard', ctor: ReferralsReciprocityScorecardComponent },
  'report-gallery': { tag: 'mj-referrals-report-gallery', ctor: ReferralsReportGalleryComponent },
} as const;

type ComponentKey = keyof typeof COMPONENT_TAGS;

async function boot(): Promise<void> {
  installMockProvider();

  const search = new URLSearchParams(window.location.search);
  const requested = (search.get('component') ?? 'ops-telemetry') as ComponentKey;
  const theme = search.get('theme') === 'dark' ? 'dark' : 'light';
  document.documentElement.setAttribute('data-theme', theme);

  const mockNavService = {
    QueryParamChanged$: EMPTY,
    ObserveTabQueryParams: () => EMPTY,
    IsTabShowingResource: () => true,
    OpenEntityRecord: () => {},
    OpenNavItemByName: () => {},
  };

  const app = await createApplication({
    providers: [
      provideZoneChangeDetection(),
      { provide: NavigationService, useValue: mockNavService },
    ],
  });

  const entry = COMPONENT_TAGS[requested] ?? COMPONENT_TAGS['ops-telemetry'];
  if (!customElements.get(entry.tag)) {
    const elCtor = createCustomElement(entry.ctor, { injector: app.injector });
    customElements.define(entry.tag, elCtor);
  }

  const mount = document.getElementById('mount');
  if (!mount) {
    throw new Error('#mount container not found');
  }
  mount.innerHTML = '';
  const el = document.createElement(entry.tag);
  mount.appendChild(el);

  // Allow ngOnInit async RunView/RunViews batches + OnPush markForCheck to settle
  await new Promise((resolve) => setTimeout(resolve, 650));
  document.documentElement.dataset['ready'] = 'true';
}

void boot().catch((err: Error) => {
  console.error('[primitives-harness] fatal:', err);
  document.documentElement.dataset['error'] = err.message;
});
