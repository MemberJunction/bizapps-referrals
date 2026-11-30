import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, OnInit, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { CompositeKey, Metadata, RunView } from '@memberjunction/core';
import { ResourceData } from '@memberjunction/core-entities';
import { RegisterClass } from '@memberjunction/global';
import { BaseResourceComponent, NavigationService } from '@memberjunction/ng-shared';
import {
  MJButtonDirective,
  MJPageBodyComponent,
  MJPageHeaderComponent,
  MJPageLayoutComponent,
} from '@memberjunction/ng-ui-components';
import {
  MJBadgeComponent,
  MJCardBodyDirective,
  MJCardComponent,
  MJCardHeaderDirective,
  MJIconComponent,
  MJRowComponent,
  MJRowContentDirective,
  MJRowLeadingDirective,
  MJRowTrailingDirective,
  MJStatTileComponent,
  MJSurfaceBodyDirective,
  MJSurfaceComponent,
} from '@memberjunction/ui-primitives-core/angular';
import { CascadeRoutingService, ReferralTelemetry, UUIDsEqual } from '@mj-biz-apps/referrals-core';
import {
  JurisdictionEntity,
  PracticeAreaEntity,
  ProfessionalJurisdictionEntity,
  ProfessionalPracticeAreaEntity,
  ProfessionalProfileEntity,
  ReferralAssignmentEntity,
  ReferralEscalationEntity,
  ReferralRequestEntity,
  ReferralsEngineBase,
} from '@mj-biz-apps/referrals-entities';
import { OpsTelemetryPreferences, ReferralsUiStateHelper } from '../services/referrals-ui-state.service.js';

export interface SupplyDemandGapRow {
  PracticeAreaID: string;
  PracticeAreaName: string;
  JurisdictionID: string;
  JurisdictionName: string;
  VerifiedSupply: number;
  OpenDemand: number;
  ExhaustedDemand: number;
  GapStatus: 'Surplus' | 'Balanced' | 'Deficit';
}

/**
 * Tab 3: Ops Telemetry — Variant C Ops Command.
 */
@RegisterClass(BaseResourceComponent, 'ReferralsOpsTelemetryResource')
@Component({
  standalone: true,
  selector: 'mj-referrals-ops-telemetry',
  changeDetection: ChangeDetectionStrategy.OnPush,
  imports: [
    CommonModule,
    FormsModule,
    MJButtonDirective,
    MJPageLayoutComponent,
    MJPageHeaderComponent,
    MJPageBodyComponent,
    MJSurfaceComponent,
    MJSurfaceBodyDirective,
    MJCardComponent,
    MJCardHeaderDirective,
    MJCardBodyDirective,
    MJStatTileComponent,
    MJBadgeComponent,
    MJRowComponent,
    MJRowLeadingDirective,
    MJRowContentDirective,
    MJRowTrailingDirective,
    MJIconComponent,
  ],
  template: `
    <mj-page-layout>
      <mj-page-header Title="Referrals Ops Command" Icon="fa-solid fa-chart-line">
        <div class="ops-toolbar" actions>
          <label class="toggle-chip">
            <input type="checkbox" [(ngModel)]="Prefs.ShowExhaustedOnly" (ngModelChange)="OnToggleChange()" />
            <span>Exhausted Only</span>
          </label>
          <button type="button" mjButton Variant="outline" Size="sm" (click)="RunSlaSweep()" [disabled]="IsSweeping">
            {{ IsSweeping ? 'Sweeping...' : 'Sweep Expired SLAs' }}
          </button>
          <button type="button" mjButton Variant="outline" Size="sm" (click)="Refresh()">Refresh</button>
        </div>
      </mj-page-header>
      <mj-page-body>
        <mj-surface class="ops-container" Level="bare" [Frameless]="true" Padding="none">
          <div mjSurfaceBody class="ops-body">
            @if (SweepSummary) {
              <mj-row Density="sm" Tone="info" class="sweep-banner">
                <span mjRowLeading><mj-icon Name="info" Size="sm" Tone="info" [Decorative]="true" /></span>
                <span mjRowContent>{{ SweepSummary }}</span>
              </mj-row>
            }

            <div class="kpi-grid">
              <mj-stat-tile Label="Total Requests" [Value]="Requests.length" Size="sm" />
              <mj-stat-tile Label="Pending SLA Offers" [Value]="OfferedCount" Size="sm" />
              <mj-stat-tile Label="Accepted" [Value]="AcceptedCount" Size="sm" />
              <mj-stat-tile Label="Exhausted" [Value]="ExhaustedCount" Size="sm" />
              <mj-stat-tile Label="Acceptance Rate" [Value]="FormattedAcceptanceRatePct" Size="sm" />
              <mj-stat-tile Label="Avg Cascade Step" [Value]="FormattedAverageCascadeStep" Size="sm" />
              <mj-stat-tile Label="Conflict Rejections" [Value]="ConflictRejectionCount" Size="sm" />
              <mj-stat-tile Label="Expired SLAs" [Value]="ExpiredAssignmentCount" Size="sm" />
              <mj-stat-tile
                class="kpi-card--link"
                Label="Open Escalations"
                [Value]="OpenEscalationCount"
                [Interactive]="true"
                [Tone]="OpenEscalationCount > 0 ? 'warning' : 'neutral'"
                Size="sm"
                [AriaLabel]="'Open Escalation Console, ' + OpenEscalationCount + ' open escalations'"
                (AfterActivate)="OpenEscalationConsole()"
              />
            </div>

            <mj-card class="table-card" Level="base" Padding="md" Gap="sm">
              <div mjCardHeader>
                <mj-row Density="xs" class="table-header-row">
                  <span mjRowLeading><mj-icon Name="activity" Size="sm" Tone="info" [Decorative]="true" /></span>
                  <h3 mjRowContent class="table-card-title">Supply-Demand Gap Matrix (Practice Area &times; Jurisdiction)</h3>
                  <span mjRowTrailing>
                    <mj-badge Tone="neutral" Variant="subtle" Size="xs" [Pill]="true">
                      {{ SupplyDemandMatrix.length }} segments
                    </mj-badge>
                  </span>
                </mj-row>
              </div>
              <div mjCardBody class="table-scroll">
                <table>
                  <thead>
                    <tr>
                      <th>Practice Area</th>
                      <th>Jurisdiction</th>
                      <th>Verified Supply</th>
                      <th>Open Demand</th>
                      <th>Exhausted</th>
                      <th>Coverage</th>
                    </tr>
                  </thead>
                  <tbody>
                    @for (row of SupplyDemandMatrix; track row.PracticeAreaID + ':' + row.JurisdictionID) {
                      <tr>
                        <td>{{ row.PracticeAreaName }}</td>
                        <td>{{ row.JurisdictionName }}</td>
                        <td>{{ row.VerifiedSupply }}</td>
                        <td>{{ row.OpenDemand }}</td>
                        <td>{{ row.ExhaustedDemand }}</td>
                        <td>
                          <mj-badge
                            [Tone]="GetGapTone(row.GapStatus)"
                            Variant="subtle"
                            Size="xs"
                            [Pill]="true"
                            [attr.data-gap]="row.GapStatus"
                          >
                            {{ row.GapStatus }}
                          </mj-badge>
                        </td>
                      </tr>
                    } @empty {
                      <tr>
                        <td colspan="6" class="empty-cell">No supply-demand activity recorded yet.</td>
                      </tr>
                    }
                  </tbody>
                </table>
              </div>
            </mj-card>

            <mj-card class="table-card" Level="base" Padding="md" Gap="sm">
              <div mjCardHeader>
                <mj-row Density="xs" class="table-header-row">
                  <span mjRowLeading><mj-icon Name="chart-line" Size="sm" Tone="info" [Decorative]="true" /></span>
                  <h3 mjRowContent class="table-card-title">Active Referral Cascade Pipeline</h3>
                  <span mjRowTrailing>
                    <mj-badge Tone="neutral" Variant="subtle" Size="xs" [Pill]="true">
                      {{ VisibleRequests.length }} requests
                    </mj-badge>
                  </span>
                </mj-row>
              </div>
              <div mjCardBody class="table-scroll">
                <table>
                  <thead>
                    <tr>
                      <th>Request #</th>
                      <th>Matter</th>
                      <th>Status</th>
                      <th>Cascade Step</th>
                      <th>Submitted</th>
                    </tr>
                  </thead>
                  <tbody>
                    @for (r of VisibleRequests; track r.ID) {
                      <tr (click)="OpenRequest(r.ID)">
                        <td>{{ r.RequestNumber }}</td>
                        <td>{{ r.MatterTitle }}</td>
                        <td>
                          <mj-badge
                            [Tone]="GetRequestStatusTone(r.Status)"
                            Variant="subtle"
                            Size="xs"
                            [Pill]="true"
                            [attr.data-status]="r.Status"
                          >
                            {{ r.Status }}
                          </mj-badge>
                        </td>
                        <td>#{{ r.CurrentCascadeStep }}</td>
                        <td>{{ r.SubmittedAt ? (r.SubmittedAt | date:'short') : 'Draft' }}</td>
                      </tr>
                    } @empty {
                      <tr>
                        <td colspan="5" class="empty-cell">No referral requests found.</td>
                      </tr>
                    }
                  </tbody>
                </table>
              </div>
            </mj-card>
          </div>
        </mj-surface>
      </mj-page-body>
    </mj-page-layout>
  `,
  styles: [`
    .ops-toolbar { display: flex; gap: var(--mj-space-2-5, 0.6rem); align-items: center; }
    .toggle-chip { display: flex; gap: var(--mj-space-1-5, 0.35rem); align-items: center; font-size: 0.82rem; color: var(--mj-text-secondary); }
    .ops-container { padding: var(--mj-space-5, 1.25rem); width: 100%; }
    .ops-body { display: flex; flex-direction: column; gap: var(--mj-space-4, 1rem); }
    .sweep-banner { font-size: 0.86rem; }
    .kpi-grid { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: var(--mj-space-3-5, 0.9rem); }
    .table-card { margin-bottom: var(--mj-space-2, 0.5rem); }
    .table-header-row {
      width: 100%;
      --mj-row-padding-inline: 0;
      --mj-row-padding-block: 0;
      --mj-row-min-height: auto;
    }
    .table-card-title { margin: 0; font-size: 1rem; color: var(--mj-text-primary); }
    .table-scroll { overflow-x: auto; }
    table { width: 100%; border-collapse: collapse; font-size: 0.86rem; }
    th, td {
      text-align: left;
      padding: var(--mj-space-2, 0.55rem) var(--mj-space-2-5, 0.65rem);
      border-bottom: 1px solid var(--mj-border-default);
      color: var(--mj-text-primary);
    }
    th { color: var(--mj-text-secondary); font-weight: 600; }
    tbody tr { cursor: pointer; }
    tbody tr:hover { background: var(--mj-bg-surface-hover); }
    .empty-cell { text-align: center; color: var(--mj-text-secondary); padding: var(--mj-space-6, 1.5rem); }
  `],
})
export class ReferralsOpsTelemetryComponent extends BaseResourceComponent implements OnInit {
  private readonly cdr = inject(ChangeDetectorRef);
  protected readonly navService = inject(NavigationService);

  public Requests: ReferralRequestEntity[] = [];
  public Assignments: ReferralAssignmentEntity[] = [];
  public PracticeAreas: PracticeAreaEntity[] = [];
  public Jurisdictions: JurisdictionEntity[] = [];
  public Profiles: ProfessionalProfileEntity[] = [];
  public PracticeLinks: ProfessionalPracticeAreaEntity[] = [];
  public JurisdictionLinks: ProfessionalJurisdictionEntity[] = [];
  public Prefs: OpsTelemetryPreferences = { ShowExhaustedOnly: false };
  public IsSweeping = false;
  public SweepSummary = '';

  public get OfferedCount(): number {
    return this.Assignments.filter((a) => a.Status === 'Offered').length;
  }

  public get AcceptedCount(): number {
    return this.Requests.filter((r) => r.Status === 'Accepted' || r.Status === 'Completed').length;
  }

  public get ExhaustedCount(): number {
    return this.Requests.filter((r) => r.Status === 'Exhausted').length;
  }

  public get ConflictRejectionCount(): number {
    return this.Assignments.filter((a) => a.Status === 'ConflictRejected').length;
  }

  public get ExpiredAssignmentCount(): number {
    return this.Assignments.filter((a) => a.Status === 'Expired').length;
  }

  public get AcceptanceRatePct(): number {
    const routedOrDone = this.Requests.filter((r) => r.Status !== 'Draft').length;
    return routedOrDone === 0 ? 0 : (this.AcceptedCount / routedOrDone) * 100;
  }

  public get FormattedAcceptanceRatePct(): string {
    const val = Math.round(this.AcceptanceRatePct * 10) / 10;
    return `${val % 1 === 0 ? val.toFixed(0) : val.toFixed(1)}%`;
  }

  public get AverageCascadeStep(): number {
    const accepted = this.Requests.filter((r) => r.Status === 'Accepted' || r.Status === 'Completed');
    if (accepted.length === 0) return 0;
    const sum = accepted.reduce((acc, r) => acc + (r.CurrentCascadeStep || 1), 0);
    return sum / accepted.length;
  }

  public get FormattedAverageCascadeStep(): string {
    return (Math.round(this.AverageCascadeStep * 10) / 10).toFixed(1);
  }

  public GetGapTone(gap: SupplyDemandGapRow['GapStatus']): 'success' | 'error' | 'info' {
    if (gap === 'Surplus') return 'success';
    if (gap === 'Deficit') return 'error';
    return 'info';
  }

  public GetRequestStatusTone(status: ReferralRequestEntity['Status'] | string): 'success' | 'error' | 'warning' | 'info' {
    if (status === 'Accepted' || status === 'Completed') return 'success';
    if (status === 'Exhausted') return 'error';
    if (status === 'Submitted') return 'warning';
    return 'info';
  }

  /** Memoized by {@link Refresh}; recomputed only when the underlying data reloads, not on every CD cycle. */
  public SupplyDemandMatrix: SupplyDemandGapRow[] = [];
  public Escalations: ReferralEscalationEntity[] = [];

  public get OpenEscalationCount(): number {
    return this.Escalations.filter((e) => e.Status === 'Open' || e.Status === 'Acknowledged').length;
  }

  private computeSupplyDemandMatrix(): SupplyDemandGapRow[] {
    const verifiedIds = new Set(
      this.Profiles.filter((p) => p.IsActive && p.VerificationStatus === 'Verified').map((p) => p.ID.toLowerCase()),
    );
    const pairs = new Map<string, { paId: string; jurId: string }>();

    for (const req of this.Requests) {
      const key = `${req.PracticeAreaID.toLowerCase()}:${req.JurisdictionID.toLowerCase()}`;
      if (!pairs.has(key)) {
        pairs.set(key, { paId: req.PracticeAreaID, jurId: req.JurisdictionID });
      }
    }

    const rows: SupplyDemandGapRow[] = [];
    for (const pair of pairs.values()) {
      const paName = this.PracticeAreas.find((pa) => UUIDsEqual(pa.ID, pair.paId))?.Name ?? pair.paId;
      const jurName = this.Jurisdictions.find((j) => UUIDsEqual(j.ID, pair.jurId))?.Name ?? pair.jurId;

      const paPros = new Set(
        this.PracticeLinks.filter((l) => UUIDsEqual(l.PracticeAreaID, pair.paId)).map((l) => l.ProfessionalProfileID.toLowerCase()),
      );
      const verifiedSupply = this.JurisdictionLinks.filter(
        (l) =>
          UUIDsEqual(l.JurisdictionID, pair.jurId) &&
          l.StandingStatus === 'GoodStanding' &&
          paPros.has(l.ProfessionalProfileID.toLowerCase()) &&
          verifiedIds.has(l.ProfessionalProfileID.toLowerCase()),
      ).length;

      const matchingReqs = this.Requests.filter(
        (r) => UUIDsEqual(r.PracticeAreaID, pair.paId) && UUIDsEqual(r.JurisdictionID, pair.jurId),
      );
      const openDemand = matchingReqs.filter((r) => r.Status === 'Submitted' || r.Status === 'Routed').length;
      const exhaustedDemand = matchingReqs.filter((r) => r.Status === 'Exhausted').length;

      const gapStatus: SupplyDemandGapRow['GapStatus'] =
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

  public get VisibleRequests(): ReferralRequestEntity[] {
    if (this.Prefs.ShowExhaustedOnly) {
      return this.Requests.filter((r) => r.Status === 'Exhausted');
    }
    return this.Requests;
  }

  async ngOnInit(): Promise<void> {
    super.ngOnInit();
    this.Prefs = ReferralsUiStateHelper.LoadOpsPreferences();
    await this.Refresh();
    ReferralTelemetry.RecordOperation({
      Operation: 'OpsTelemetryView',
      Route: 'app/Referrals/ops-telemetry',
      ElapsedMs: 1,
    });
    this.NotifyLoadComplete();
    this.cdr.markForCheck();
  }

  public async OnToggleChange(): Promise<void> {
    await ReferralsUiStateHelper.SaveOpsPreferences(this.Prefs);
    this.cdr.markForCheck();
  }

  public async Refresh(): Promise<void> {
    const md = new Metadata();
    const rv =
      Metadata.Provider && typeof RunView.FromMetadataProvider === 'function'
        ? RunView.FromMetadataProvider(Metadata.Provider)
        : new RunView();

    const [, results] = await Promise.all([
      ReferralsEngineBase.Instance.Config(false, md.CurrentUser),
      rv.RunViews(
        [
          { EntityName: 'MJ_BizApps_Referrals: Referral Requests', OrderBy: '__mj_CreatedAt DESC', ResultType: 'simple' },
          { EntityName: 'MJ_BizApps_Referrals: Referral Assignments', OrderBy: '__mj_CreatedAt DESC', ResultType: 'simple' },
          { EntityName: 'MJ_BizApps_Referrals: Professional Profiles', ExtraFilter: 'IsActive = 1', ResultType: 'simple' },
          { EntityName: 'MJ_BizApps_Referrals: Professional Practice Areas', ResultType: 'simple' },
          { EntityName: 'MJ_BizApps_Referrals: Professional Jurisdictions', ResultType: 'simple' },
          { EntityName: 'MJ_BizApps_Referrals: Referral Escalations', ResultType: 'simple' },
        ],
        md.CurrentUser,
      ),
    ]);
    this.Requests = results[0]?.Success ? (results[0].Results as ReferralRequestEntity[]) : [];
    this.Assignments = results[1]?.Success ? (results[1].Results as ReferralAssignmentEntity[]) : [];
    this.PracticeAreas = [...ReferralsEngineBase.Instance.ActivePracticeAreas];
    this.Jurisdictions = [...ReferralsEngineBase.Instance.ActiveJurisdictions];
    this.Profiles = results[2]?.Success ? (results[2].Results as ProfessionalProfileEntity[]) : [];
    this.PracticeLinks = results[3]?.Success ? (results[3].Results as ProfessionalPracticeAreaEntity[]) : [];
    this.JurisdictionLinks = results[4]?.Success ? (results[4].Results as ProfessionalJurisdictionEntity[]) : [];
    this.Escalations = results[5]?.Success ? (results[5].Results as ReferralEscalationEntity[]) : [];
    this.SupplyDemandMatrix = this.computeSupplyDemandMatrix();
    this.cdr.markForCheck();
  }

  public OpenEscalationConsole(): void {
    void this.navService.OpenNavItemByName('Escalations');
  }

  public async RunSlaSweep(): Promise<void> {
    this.IsSweeping = true;
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      const res = await CascadeRoutingService.SweepExpiredSLAs(new Date(), md.CurrentUser);
      this.SweepSummary = `SLA Sweep complete: ${res.ExpiredCount} expired, ${res.CascadedCount} cascaded, ${res.ExhaustedCount} exhausted.`;
      await this.Refresh();
    } finally {
      this.IsSweeping = false;
      this.cdr.markForCheck();
    }
  }

  public OpenRequest(id: string): void {
    this.navService.OpenEntityRecord('MJ_BizApps_Referrals: Referral Requests', CompositeKey.FromID(id));
  }

  async GetResourceDisplayName(_data: ResourceData): Promise<string> {
    return 'Ops Telemetry';
  }

  async GetResourceIconClass(_data: ResourceData): Promise<string> {
    return 'fa-solid fa-chart-line';
  }
}
