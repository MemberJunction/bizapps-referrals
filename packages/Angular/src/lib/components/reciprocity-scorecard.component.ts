import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, ChangeDetectorRef, Component, OnInit, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { CompositeKey, IMetadataProvider, IRunViewProvider, Metadata, RunView } from '@memberjunction/core';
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
import { CurrentUtcQuarter, ReciprocityPeriod, ReciprocityScorecardService, ReferralTelemetry } from '@mj-biz-apps/referrals-core';
import { ProfessionalProfileEntity, ReciprocitySnapshotEntity } from '@mj-biz-apps/referrals-entities';
import { ReferralsUiStateHelper } from '../services/referrals-ui-state.service.js';

interface QuarterOption {
  Label: string;
  Period: ReciprocityPeriod;
}

interface ScorecardRow {
  ProfessionalProfileID: string;
  DisplayName: string;
  ReadinessScore: number;
  Sent: number;
  Received: number;
  Accepted: number;
  Resolved: number;
  AcceptanceRate: number;
  MedianResponseHours: number | null;
  SLABreachCount: number;
  ReciprocityIndex: number;
  AttributedFeeTotal: number;
}

function periodKey(period: ReciprocityPeriod): string {
  return period.Start.toISOString();
}

/**
 * Tab 7: Reciprocity Scorecard — quarter-over-quarter give/receive balance ranking across
 * all professionals, driving ReadinessScore and ReciprocityIndex.
 */
@RegisterClass(BaseResourceComponent, 'ReferralsReciprocityScorecardResource')
@Component({
  standalone: true,
  selector: 'mj-referrals-reciprocity-scorecard',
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
      <mj-page-header Title="Reciprocity Scorecard" Icon="fa-solid fa-arrows-rotate">
        <div class="scorecard-toolbar" actions>
          <label class="quarter-select">
            <span>Quarter</span>
            <select [(ngModel)]="SelectedQuarterKey" (ngModelChange)="OnQuarterChange()">
              @for (q of AvailableQuarters; track q.Label) {
                <option [value]="GetQuarterKey(q)">{{ q.Label }}</option>
              }
            </select>
          </label>
          <button type="button" mjButton Variant="primary" Size="sm" (click)="Recompute()" [disabled]="IsRecomputing">
            {{ IsRecomputing ? 'Recomputing...' : 'Recompute' }}
          </button>
        </div>
      </mj-page-header>
      <mj-page-body>
        <mj-surface class="scorecard-container" Level="bare" [Frameless]="true" Padding="none">
          <div mjSurfaceBody class="scorecard-body">
            @if (RecomputeSummary) {
              <mj-row Density="sm" Tone="success" class="recompute-banner">
                <span mjRowLeading><mj-icon Name="check" Size="sm" Tone="success" [Decorative]="true" /></span>
                <span mjRowContent>{{ RecomputeSummary }}</span>
              </mj-row>
            }

            <div class="kpi-grid">
              <mj-stat-tile Label="Professionals Tracked" [Value]="Rows.length" Size="sm" />
              <mj-stat-tile Label="Avg Acceptance Rate" [Value]="FormattedAvgAcceptanceRate" Size="sm" />
              <mj-stat-tile Label="Total SLA Breaches" [Value]="TotalSlaBreaches" Size="sm" />
              <mj-stat-tile Label="Total Attributed Fees" [Value]="FormattedTotalAttributedFees" Size="sm" />
            </div>

            <mj-card class="table-card" Level="base" Padding="md" Gap="sm">
              <div mjCardHeader>
                <mj-row Density="xs" class="scorecard-header-row">
                  <span mjRowLeading>
                    <mj-icon Name="chart-line" Size="sm" Tone="info" [Decorative]="true" />
                  </span>
                  <span mjRowContent class="scorecard-card-title">Quarterly Specialist Reciprocity</span>
                  <span mjRowTrailing>
                    <mj-badge Tone="neutral" Variant="subtle" Size="xs" [Pill]="true">
                      {{ Rows.length }} tracked
                    </mj-badge>
                  </span>
                </mj-row>
              </div>
              <div mjCardBody class="table-scroll">
                <table>
                  <thead>
                    <tr>
                      <th>Professional</th>
                      <th>Readiness</th>
                      <th>Sent</th>
                      <th>Received</th>
                      <th>Accepted</th>
                      <th>Resolved</th>
                      <th>Acceptance Rate</th>
                      <th>Median Response (h)</th>
                      <th>SLA Breaches</th>
                      <th>Reciprocity Index</th>
                      <th>Attributed Fees</th>
                    </tr>
                  </thead>
                  <tbody>
                    @for (row of Rows; track row.ProfessionalProfileID) {
                      <tr>
                        <td>
                          <button
                            type="button"
                            mjButton
                            Variant="flat"
                            Size="sm"
                            [AriaLabel]="'Open professional profile for ' + row.DisplayName"
                            (click)="OpenProfessionalRecord(row.ProfessionalProfileID)"
                          >
                            {{ row.DisplayName }}
                          </button>
                        </td>
                        <td>
                          <mj-badge
                            class="readiness-badge"
                            [Tone]="row.ReadinessScore >= 80 ? 'success' : row.ReadinessScore >= 50 ? 'warning' : 'neutral'"
                            Variant="subtle"
                            Size="xs"
                            [Pill]="true"
                            [AriaLabel]="'Readiness score ' + row.ReadinessScore"
                          >
                            {{ row.ReadinessScore | number:'1.0-0' }}
                          </mj-badge>
                        </td>
                        <td>{{ row.Sent }}</td>
                        <td>{{ row.Received }}</td>
                        <td>{{ row.Accepted }}</td>
                        <td>{{ row.Resolved }}</td>
                        <td>
                          <div class="rate-bar-track">
                            <div class="rate-bar-fill" [style.width.%]="row.AcceptanceRate"></div>
                          </div>
                          <span class="rate-bar-label">{{ row.AcceptanceRate | number:'1.0-1' }}%</span>
                        </td>
                        <td>{{ row.MedianResponseHours != null ? (row.MedianResponseHours | number:'1.0-1') : '—' }}</td>
                        <td>{{ row.SLABreachCount }}</td>
                        <td><strong>{{ row.ReciprocityIndex | number:'1.2-3' }}</strong></td>
                        <td>{{ row.AttributedFeeTotal | number:'1.0-2' }}</td>
                      </tr>
                    } @empty {
                      <tr>
                        <td colspan="11" class="empty-cell">No reciprocity snapshots for this period yet. Click Recompute to generate them.</td>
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
    .scorecard-toolbar { display: flex; gap: var(--mj-space-3, 0.75rem); align-items: center; }
    .quarter-select { display: flex; align-items: center; gap: var(--mj-space-1-5, 0.4rem); font-size: 0.82rem; color: var(--mj-text-secondary); }
    .quarter-select select {
      background: var(--mj-bg-surface);
      border: 1px solid var(--mj-border-default);
      border-radius: var(--mj-radius-sm, 6px);
      padding: var(--mj-space-1-5, 0.35rem) var(--mj-space-2, 0.55rem);
      color: var(--mj-text-primary);
      font-size: 0.85rem;
    }
    .scorecard-container { padding: var(--mj-space-5, 1.25rem); max-width: 1300px; margin: 0 auto; width: 100%; }
    .scorecard-body { display: flex; flex-direction: column; gap: var(--mj-space-4, 1.1rem); }
    .recompute-banner { font-size: 0.85rem; }
    .kpi-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); gap: var(--mj-space-3, 0.75rem); }
    .scorecard-header-row {
      width: 100%;
      --mj-row-padding-inline: 0;
      --mj-row-padding-block: 0;
      --mj-row-min-height: auto;
    }
    .scorecard-card-title { font-size: 0.92rem; font-weight: 600; color: var(--mj-text-primary); }
    .table-scroll { overflow-x: auto; }
    table { width: 100%; border-collapse: collapse; font-size: 0.82rem; }
    th { text-align: left; padding: var(--mj-space-2, 0.5rem) var(--mj-space-2-5, 0.6rem); color: var(--mj-text-secondary); font-size: 0.72rem; text-transform: uppercase; letter-spacing: 0.03em; border-bottom: 1px solid var(--mj-border-default); }
    td { padding: var(--mj-space-2, 0.5rem) var(--mj-space-2-5, 0.6rem); color: var(--mj-text-primary); border-bottom: 1px solid var(--mj-border-default); }
    .empty-cell { text-align: center; color: var(--mj-text-secondary); padding: var(--mj-space-6, 1.5rem) 0; }
    .rate-bar-track {
      display: inline-block;
      width: 60px;
      height: 6px;
      border-radius: var(--mj-radius-full, 999px);
      background: var(--mj-border-default);
      overflow: hidden;
      vertical-align: middle;
      margin-right: var(--mj-space-1-5, 0.4rem);
    }
    .rate-bar-fill { height: 100%; background: var(--mj-brand-primary); }
    .rate-bar-label { font-size: 0.78rem; color: var(--mj-text-secondary); }
  `],
})
export class ReferralsReciprocityScorecardComponent extends BaseResourceComponent implements OnInit {
  private readonly cdr = inject(ChangeDetectorRef);
  protected readonly navService = inject(NavigationService);

  public AvailableQuarters: QuarterOption[] = [];
  public SelectedQuarterKey = '';
  public Rows: ScorecardRow[] = [];
  public IsRecomputing = false;
  public RecomputeSummary = '';
  private refreshSequence = 0;

  async ngOnInit(): Promise<void> {
    super.ngOnInit();
    queueMicrotask(() => this.NotifyLoadStarted());
    this.BuildAvailableQuarters();
    const prefs = ReferralsUiStateHelper.LoadReciprocityScorecardPreferences();
    const matching = this.AvailableQuarters.find((q) => periodKey(q.Period) === prefs.SelectedPeriodStartIso);
    this.SelectedQuarterKey = matching ? this.GetQuarterKey(matching) : this.GetQuarterKey(this.AvailableQuarters[0]);
    await this.Refresh();
    ReferralTelemetry.RecordOperation({
      Operation: 'ReciprocityScorecardView',
      Route: 'app/Referrals/reciprocity-scorecard',
      ElapsedMs: 1,
    });
    this.NotifyLoadComplete();
    this.cdr.markForCheck();
  }

  private BuildAvailableQuarters(): void {
    const now = new Date();
    const quarters: QuarterOption[] = [];
    for (let i = 0; i < 6; i++) {
      const asOf = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - i * 3, 1));
      const period = CurrentUtcQuarter(asOf);
      const quarterNumber = Math.floor(period.Start.getUTCMonth() / 3) + 1;
      quarters.push({ Label: `Q${quarterNumber} ${period.Start.getUTCFullYear()}`, Period: period });
    }
    this.AvailableQuarters = quarters;
  }

  public GetQuarterKey(q: QuarterOption): string {
    return periodKey(q.Period);
  }

  private GetSelectedPeriod(): ReciprocityPeriod {
    const found = this.AvailableQuarters.find((q) => this.GetQuarterKey(q) === this.SelectedQuarterKey);
    return found ? found.Period : CurrentUtcQuarter();
  }

  public async OnQuarterChange(): Promise<void> {
    await ReferralsUiStateHelper.SaveReciprocityScorecardPreferences({ SelectedPeriodStartIso: this.SelectedQuarterKey });
    await this.Refresh();
    this.cdr.markForCheck();
  }

  public async Refresh(): Promise<void> {
    const seq = ++this.refreshSequence;
    const period = this.GetSelectedPeriod();
    const md = new Metadata();
    const rv =
      Metadata.Provider && typeof RunView.FromMetadataProvider === 'function'
        ? RunView.FromMetadataProvider(Metadata.Provider)
        : new RunView();
    const periodStartIso = period.Start.toISOString().slice(0, 10);
    const periodEndIso = period.End.toISOString().slice(0, 10);

    const snapshotsRes = await rv.RunView<ReciprocitySnapshotEntity>(
      {
        EntityName: 'MJ_BizApps_Referrals: Reciprocity Snapshots',
        ExtraFilter: `PeriodStart = '${periodStartIso}' AND PeriodEnd = '${periodEndIso}'`,
        OrderBy: 'ReciprocityIndex DESC',
        ResultType: 'simple',
      },
      md.CurrentUser,
    );

    if (seq !== this.refreshSequence) {
      return;
    }

    if (!snapshotsRes.Success || snapshotsRes.Results.length === 0) {
      this.Rows = [];
      this.cdr.markForCheck();
      return;
    }

    const profileIds = [...new Set(snapshotsRes.Results.map((s) => `'${s.ProfessionalProfileID}'`))];
    const profilesRes = await rv.RunView<ProfessionalProfileEntity>(
      {
        EntityName: 'MJ_BizApps_Referrals: Professional Profiles',
        ExtraFilter: `ID IN (${profileIds.join(', ')})`,
        ResultType: 'simple',
      },
      md.CurrentUser,
    );

    if (seq !== this.refreshSequence) {
      return;
    }

    const profilesById = new Map<string, ProfessionalProfileEntity>();
    if (profilesRes.Success) {
      for (const p of profilesRes.Results) {
        profilesById.set(p.ID, p);
      }
    }

    this.Rows = snapshotsRes.Results.map((s) => {
      const profile = profilesById.get(s.ProfessionalProfileID);
      return {
        ProfessionalProfileID: s.ProfessionalProfileID,
        DisplayName: profile?.DisplayName ?? s.ProfessionalProfileID,
        ReadinessScore: profile?.ReadinessScore ?? 0,
        Sent: s.ReferralsSent,
        Received: s.ReferralsReceived,
        Accepted: s.ReferralsAccepted,
        Resolved: s.ReferralsResolved,
        // AcceptanceRate is persisted as a 0..1 fraction; convert to a 0..100
        // percentage here so the template's bare `%` suffix renders correctly.
        AcceptanceRate: s.AcceptanceRate * 100,
        MedianResponseHours: s.MedianResponseHours,
        SLABreachCount: s.SLABreachCount,
        ReciprocityIndex: s.ReciprocityIndex,
        AttributedFeeTotal: s.AttributedFeeTotal,
      };
    }).sort((a, b) => b.ReciprocityIndex - a.ReciprocityIndex);
    this.cdr.markForCheck();
  }

  public get AvgAcceptanceRate(): number {
    if (this.Rows.length === 0) return 0;
    return this.Rows.reduce((sum, r) => sum + r.AcceptanceRate, 0) / this.Rows.length;
  }

  public get FormattedAvgAcceptanceRate(): string {
    const val = Math.round(this.AvgAcceptanceRate * 10) / 10;
    return `${val % 1 === 0 ? val.toFixed(0) : val.toFixed(1)}%`;
  }

  public get TotalSlaBreaches(): number {
    return this.Rows.reduce((sum, r) => sum + r.SLABreachCount, 0);
  }

  public get TotalAttributedFees(): number {
    return this.Rows.reduce((sum, r) => sum + r.AttributedFeeTotal, 0);
  }

  public get FormattedTotalAttributedFees(): string {
    return Math.round(this.TotalAttributedFees).toLocaleString('en-US');
  }

  public async Recompute(): Promise<void> {
    this.IsRecomputing = true;
    this.RecomputeSummary = '';
    this.cdr.markForCheck();
    try {
      const md = new Metadata();
      const provider = Metadata.Provider as IMetadataProvider & IRunViewProvider;
      const period = this.GetSelectedPeriod();
      const result = await ReciprocityScorecardService.RecomputeSnapshots(md.CurrentUser, provider, period);
      this.RecomputeSummary = `Recomputed ${result.ProcessedCount} professional scorecard(s) for the selected period.`;
      await this.Refresh();
    } catch (err) {
      this.RecomputeSummary = err instanceof Error ? `Recompute failed: ${err.message}` : 'Recompute failed.';
    } finally {
      this.IsRecomputing = false;
      this.cdr.markForCheck();
    }
  }

  public OpenProfessionalRecord(id: string): void {
    this.navService.OpenEntityRecord('MJ_BizApps_Referrals: Professional Profiles', CompositeKey.FromID(id));
  }

  async GetResourceDisplayName(_data: ResourceData): Promise<string> {
    return 'Reciprocity Scorecard';
  }

  async GetResourceIconClass(_data: ResourceData): Promise<string> {
    return 'fa-solid fa-arrows-rotate';
  }
}
