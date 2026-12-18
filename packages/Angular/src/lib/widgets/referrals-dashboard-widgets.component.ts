import { CommonModule } from '@angular/common';
import { ChangeDetectionStrategy, Component } from '@angular/core';
import { RegisterClass } from '@memberjunction/global';
import { BaseDashboardPart } from '@memberjunction/ng-dashboard-viewer';
import { MJButtonDirective } from '@memberjunction/ng-ui-components';
import { ReferralsFinderWidgetComponent } from '../finder-widget/referrals-finder-widget.component.js';
import {
  FormatSlaCountdown,
  LoadAnalyticsSnapshotWidgetData,
  LoadCredentialVerificationQueueWidgetData,
  LoadEscalationQueueWidgetData,
  LoadOpsKpiWidgetData,
  LoadPendingOffersWidgetData,
  LoadReciprocityLeaderboardWidgetData,
  LoadSupplyDemandGapsWidgetData,
  type AnalyticsPeriodKey,
  type AnalyticsSnapshotWidgetData,
  type CredentialVerificationWidgetItem,
  type EscalationQueueWidgetData,
  type OpsKpiWidgetData,
  type PendingOffersWidgetData,
  type ReciprocityLeaderboardWidgetData,
  type SupplyDemandGapWidgetRow,
} from './referrals-widget-data.js';
import {
  DescribeReferralsWidget,
  REFERRALS_WIDGET_END,
  REFERRALS_WIDGET_START,
  REFERRALS_WIDGET_STYLES,
  ReferralsDashboardWidgetPartBase,
  ReferralsLiveWidgetPart,
} from './referrals-widget-part-base.js';
import type { ReferralsWidgetReader } from './referrals-widget-reader.js';

export const PENDING_OFFERS_WIDGET_KEY = 'BizAppsReferrals.PendingOffersWidget';
export const OPS_KPI_WIDGET_KEY = 'BizAppsReferrals.OpsKpiWidget';
export const SUPPLY_DEMAND_GAPS_WIDGET_KEY = 'BizAppsReferrals.SupplyDemandGapsWidget';
export const ESCALATION_QUEUE_WIDGET_KEY = 'BizAppsReferrals.EscalationQueueWidget';
export const RECIPROCITY_LEADERBOARD_WIDGET_KEY = 'BizAppsReferrals.ReciprocityLeaderboardWidget';
export const ANALYTICS_SNAPSHOT_WIDGET_KEY = 'BizAppsReferrals.AnalyticsSnapshotWidget';
export const CREDENTIAL_VERIFICATION_QUEUE_WIDGET_KEY = 'BizAppsReferrals.CredentialVerificationQueueWidget';
export const REFERRALS_FINDER_WIDGET_KEY = 'BizAppsReferrals.ReferralsFinderWidget';

/**
 * Widget 1: Pending referral SLA offers for the signed-in professional (fails closed if unlinked).
 */
@RegisterClass(BaseDashboardPart, PENDING_OFFERS_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-pending-offers-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-meta-strip">
        <span>{{ data.ProfileName }}</span>
        <span>
          Capacity {{ data.ActiveReferralCount }}/{{ data.MaxConcurrentReferrals }}
          @if (data.ReadinessScore != null) {
            • Readiness {{ data.ReadinessScore | number:'1.0-0' }}
          }
        </span>
      </div>
      @if (data.Offers.length > 0) {
        <div class="ref-list">
          @for (offer of data.Offers; track offer.AssignmentID) {
            <button
              type="button"
              class="ref-list-row"
              (click)="OpenReferralRequest(offer.ReferralRequestID)"
            >
              <div class="ref-row-top">
                <span class="ref-row-title">{{ offer.RequestNumber || ('Cascade #' + offer.CascadeOrder) }} {{ offer.MatterTitle ? '— ' + offer.MatterTitle : '' }}</span>
                <span class="ref-badge" [attr.data-tone]="offer.Urgent ? 'warning' : 'info'">
                  {{ FormatCountdown(offer.SLADeadlineAt) }}
                </span>
              </div>
              <div class="ref-row-meta">
                <span>Cascade #{{ offer.CascadeOrder }}</span>
                <span>Match {{ offer.MatchScore | number:'1.0-1' }}</span>
                <span>Conflict: {{ offer.ConflictStatus }}</span>
              </div>
            </button>
          }
        </div>
      } @else {
        <p class="ref-widget-empty" role="status">No pending SLA offers right now.</p>
      }
      <div class="ref-footer-action">
        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenAppNavItem('Pro Lead Inbox')">
          Open Pro Lead Inbox
        </button>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsPendingOffersWidgetPartComponent extends ReferralsLiveWidgetPart<PendingOffersWidgetData> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(PENDING_OFFERS_WIDGET_KEY, {
    Name: 'PendingOffers',
    Title: 'Pending referral offers',
    Description: 'View pending SLA referral offers assigned to you with countdowns and match scores.',
    Icon: 'fa-solid fa-inbox',
    DefaultRowSpan: 3,
    Events: [
      {
        name: 'requestSelected',
        description: 'Fired when opening a referral request.',
        parameters: [{ name: 'referralRequestId', type: 'string', description: 'Selected referral request ID.' }],
      },
    ],
  });

  protected readonly defaultTitle = 'Pending referral offers';
  protected readonly defaultSizeClass = 'md' as const;
  public readonly HeaderIcon = 'fa-solid fa-inbox';
  public readonly EmptyText = 'No active professional profile linked to your user account.';

  public FormatCountdown(deadline: Date | string | null): string {
    return FormatSlaCountdown(deadline);
  }

  protected async read(reader: ReferralsWidgetReader): Promise<PendingOffersWidgetData | null> {
    const result = await LoadPendingOffersWidgetData(reader);
    return result.HasProfile ? result : null;
  }
}

/**
 * Widget 2: Compact Referral Operations KPI strip.
 */
@RegisterClass(BaseDashboardPart, OPS_KPI_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-ops-kpi-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-kpi-grid">
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Total Requests</span>
          <strong class="ref-kpi-value">{{ data.TotalRequests }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Pending Offers</span>
          <strong class="ref-kpi-value">{{ data.OfferedCount }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Accepted</span>
          <strong class="ref-kpi-value">{{ data.AcceptedCount }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Exhausted</span>
          <strong class="ref-kpi-value">{{ data.ExhaustedCount }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Acceptance Rate</span>
          <strong class="ref-kpi-value">{{ data.AcceptanceRatePct | number:'1.0-1' }}%</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Avg Cascade Step</span>
          <strong class="ref-kpi-value">{{ data.AverageCascadeStep | number:'1.1-1' }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Conflict Rejects</span>
          <strong class="ref-kpi-value">{{ data.ConflictRejectionCount }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Expired SLAs</span>
          <strong class="ref-kpi-value">{{ data.ExpiredAssignmentCount }}</strong>
        </div>
        <button
          type="button"
          class="ref-kpi-card ref-kpi-card--action"
          (click)="OpenAppNavItem('Escalations')"
          [attr.aria-label]="'Open Escalations, ' + data.OpenEscalationCount + ' open'"
        >
          <span class="ref-kpi-label">Open Escalations</span>
          <strong class="ref-kpi-value">{{ data.OpenEscalationCount }}</strong>
        </button>
      </div>
      <div class="ref-footer-action">
        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenAppNavItem('Ops Telemetry')">
          Open Ops Telemetry
        </button>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsOpsKpiWidgetPartComponent extends ReferralsLiveWidgetPart<OpsKpiWidgetData> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(OPS_KPI_WIDGET_KEY, {
    Name: 'OpsKpis',
    Title: 'Referral ops KPIs',
    Description: 'Track referral volume, SLA offers, acceptance rate, cascade depth, conflicts, and open escalations.',
    Icon: 'fa-solid fa-chart-line',
    DefaultRowSpan: 3,
  });

  protected readonly defaultTitle = 'Referral ops KPIs';
  protected readonly defaultSizeClass = 'md' as const;
  public readonly HeaderIcon = 'fa-solid fa-chart-line';
  public readonly EmptyText = 'No referral activity recorded yet.';

  protected async read(reader: ReferralsWidgetReader): Promise<OpsKpiWidgetData | null> {
    return LoadOpsKpiWidgetData(reader);
  }
}

/**
 * Widget 3: Supply-Demand Gap Matrix (Practice Area × Jurisdiction).
 */
@RegisterClass(BaseDashboardPart, SUPPLY_DEMAND_GAPS_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-supply-demand-gaps-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-table-wrap">
        <table class="ref-table">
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
            @for (row of data; track row.PracticeAreaID + ':' + row.JurisdictionID) {
              <tr>
                <td>{{ row.PracticeAreaName }}</td>
                <td>{{ row.JurisdictionName }}</td>
                <td>{{ row.VerifiedSupply }}</td>
                <td>{{ row.OpenDemand }}</td>
                <td>{{ row.ExhaustedDemand }}</td>
                <td>
                  <span class="ref-badge" [attr.data-tone]="GapTone(row.GapStatus)">
                    {{ row.GapStatus }}
                  </span>
                </td>
              </tr>
            }
          </tbody>
        </table>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsSupplyDemandGapsWidgetPartComponent extends ReferralsLiveWidgetPart<SupplyDemandGapWidgetRow[]> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(SUPPLY_DEMAND_GAPS_WIDGET_KEY, {
    Name: 'SupplyDemandGaps',
    Title: 'Supply-demand gaps',
    Description: 'Compare verified professional supply against open and exhausted referral demand by practice area and jurisdiction.',
    Icon: 'fa-solid fa-scale-unbalanced',
    Wide: true,
    DefaultRowSpan: 4,
  });

  protected readonly defaultTitle = 'Supply-demand gaps';
  protected readonly defaultSizeClass = 'wide' as const;
  public readonly HeaderIcon = 'fa-solid fa-scale-unbalanced';
  public readonly EmptyText = 'No supply-demand activity recorded yet.';

  public GapTone(status: SupplyDemandGapWidgetRow['GapStatus']): string {
    if (status === 'Deficit') return 'error';
    if (status === 'Surplus') return 'success';
    return 'info';
  }

  protected async read(reader: ReferralsWidgetReader): Promise<SupplyDemandGapWidgetRow[] | null> {
    const rows = await LoadSupplyDemandGapsWidgetData(reader);
    return rows.length > 0 ? rows : null;
  }
}

/**
 * Widget 4: Open & Acknowledged SLA Escalations queue.
 */
@RegisterClass(BaseDashboardPart, ESCALATION_QUEUE_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-escalation-queue-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-kpi-grid">
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Open</span>
          <strong class="ref-kpi-value">{{ data.OpenCount }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Breaches (7d)</span>
          <strong class="ref-kpi-value">{{ data.BreachesLast7Days }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Exhausted</span>
          <strong class="ref-kpi-value">{{ data.ExhaustedRequestCount }}</strong>
        </div>
      </div>
      @if (data.Items.length > 0) {
        <div class="ref-list">
          @for (item of data.Items; track item.EscalationID) {
            <button
              type="button"
              class="ref-list-row"
              (click)="OpenReferralRequest(item.ReferralRequestID)"
            >
              <div class="ref-row-top">
                <span class="ref-row-title">L{{ item.EscalationLevel }} • {{ item.RequestNumber }}</span>
                <span class="ref-badge" [attr.data-tone]="item.TriggerType === 'SLABreach' || item.TriggerType === 'CascadeExhausted' ? 'error' : 'warning'">
                  {{ item.TriggerType }}
                </span>
              </div>
              <div class="ref-row-meta">
                <span>{{ item.MatterTitle || item.SeekerName }}</span>
                <span>{{ item.CountdownText }}</span>
              </div>
            </button>
          }
        </div>
      } @else {
        <p class="ref-widget-empty" role="status">No open escalations.</p>
      }
      <div class="ref-footer-action">
        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenAppNavItem('Escalations')">
          Open Escalation Console
        </button>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsEscalationQueueWidgetPartComponent extends ReferralsLiveWidgetPart<EscalationQueueWidgetData> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(ESCALATION_QUEUE_WIDGET_KEY, {
    Name: 'EscalationQueue',
    Title: 'Open escalations',
    Description: 'Monitor open and acknowledged SLA escalations, recent breaches, and exhausted requests.',
    Icon: 'fa-solid fa-triangle-exclamation',
    DefaultRowSpan: 3,
    Events: [
      {
        name: 'requestSelected',
        description: 'Fired when opening an escalated referral request.',
        parameters: [{ name: 'referralRequestId', type: 'string', description: 'Selected referral request ID.' }],
      },
    ],
  });

  protected readonly defaultTitle = 'Open escalations';
  protected readonly defaultSizeClass = 'md' as const;
  public readonly HeaderIcon = 'fa-solid fa-triangle-exclamation';
  public readonly EmptyText = 'No open escalations.';

  protected async read(reader: ReferralsWidgetReader): Promise<EscalationQueueWidgetData | null> {
    return LoadEscalationQueueWidgetData(reader);
  }
}

/**
 * Widget 5: Quarterly Reciprocity Scorecard leaderboard.
 */
@RegisterClass(BaseDashboardPart, RECIPROCITY_LEADERBOARD_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-reciprocity-leaderboard-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-meta-strip">
        <span>{{ data.QuarterLabel }}</span>
        <span>Avg Acceptance {{ data.AvgAcceptanceRatePct | number:'1.0-1' }}% • SLA Breaches {{ data.TotalSlaBreaches }}</span>
      </div>
      <div class="ref-table-wrap">
        <table class="ref-table">
          <thead>
            <tr>
              <th>Professional</th>
              <th>Readiness</th>
              <th>Sent</th>
              <th>Received</th>
              <th>Accepted</th>
              <th>Acceptance</th>
              <th>Index</th>
            </tr>
          </thead>
          <tbody>
            @for (row of data.Rows; track row.ProfessionalProfileID) {
              <tr>
                <td>
                  <button
                    type="button"
                    class="ref-link-btn"
                    (click)="OpenProfessionalProfile(row.ProfessionalProfileID)"
                  >
                    {{ row.DisplayName }}
                  </button>
                </td>
                <td>{{ row.ReadinessScore | number:'1.0-0' }}</td>
                <td>{{ row.Sent }}</td>
                <td>{{ row.Received }}</td>
                <td>{{ row.Accepted }}</td>
                <td>{{ row.AcceptanceRatePct | number:'1.0-1' }}%</td>
                <td><strong>{{ row.ReciprocityIndex | number:'1.2-3' }}</strong></td>
              </tr>
            }
          </tbody>
        </table>
      </div>
      <div class="ref-footer-action">
        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenAppNavItem('Reciprocity')">
          Open Reciprocity Scorecard
        </button>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsReciprocityLeaderboardWidgetPartComponent extends ReferralsLiveWidgetPart<ReciprocityLeaderboardWidgetData> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(RECIPROCITY_LEADERBOARD_WIDGET_KEY, {
    Name: 'ReciprocityLeaderboard',
    Title: 'Reciprocity scorecard',
    Description: 'Quarter-to-date give/receive balance ranking across verified professionals.',
    Icon: 'fa-solid fa-arrows-rotate',
    Wide: true,
    DefaultRowSpan: 4,
    Events: [
      {
        name: 'profileSelected',
        description: 'Fired when opening a professional profile.',
        parameters: [{ name: 'professionalProfileId', type: 'string', description: 'Selected professional profile ID.' }],
      },
    ],
  });

  protected readonly defaultTitle = 'Reciprocity scorecard';
  protected readonly defaultSizeClass = 'wide' as const;
  public readonly HeaderIcon = 'fa-solid fa-arrows-rotate';
  public readonly EmptyText = 'No reciprocity snapshots generated for this quarter yet.';

  protected async read(reader: ReferralsWidgetReader): Promise<ReciprocityLeaderboardWidgetData | null> {
    const data = await LoadReciprocityLeaderboardWidgetData(reader);
    return data.Rows.length > 0 ? data : null;
  }
}

/**
 * Widget 6: Executive Analytics Snapshot (KPIs + Cascade Funnel with period filter).
 */
@RegisterClass(BaseDashboardPart, ANALYTICS_SNAPSHOT_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-analytics-snapshot-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-meta-strip">
        <span>Period</span>
        <div class="ref-pill-group">
          <button type="button" class="ref-period-btn" [class.active]="SelectedPeriod === '30d'" (click)="SetPeriod('30d')">30d</button>
          <button type="button" class="ref-period-btn" [class.active]="SelectedPeriod === '90d'" (click)="SetPeriod('90d')">90d</button>
          <button type="button" class="ref-period-btn" [class.active]="SelectedPeriod === 'all'" (click)="SetPeriod('all')">All</button>
        </div>
      </div>
      <div class="ref-kpi-grid">
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Requests</span>
          <strong class="ref-kpi-value">{{ data.TotalRequests }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Completed</span>
          <strong class="ref-kpi-value">{{ data.CompletedRequests }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Acceptance</span>
          <strong class="ref-kpi-value">{{ data.AcceptanceRatePct | number:'1.0-1' }}%</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Median Response</span>
          <strong class="ref-kpi-value">{{ data.MedianResponseHours != null ? ((data.MedianResponseHours | number:'1.0-1') + 'h') : '—' }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Avg Rating</span>
          <strong class="ref-kpi-value">{{ data.AverageRating != null ? (data.AverageRating | number:'1.1-1') : '—' }}</strong>
        </div>
        <div class="ref-kpi-card">
          <span class="ref-kpi-label">Conflict Clear</span>
          <strong class="ref-kpi-value">{{ data.ConflictClearanceRatePct | number:'1.0-0' }}%</strong>
        </div>
      </div>
      <div class="ref-bar-list">
        @for (stage of data.Funnel; track stage.StageName) {
          <div class="ref-bar-row">
            <span>{{ stage.StageName }}</span>
            <div class="ref-bar-track">
              <div class="ref-bar-fill" [style.width.%]="stage.RatePct"></div>
            </div>
            <span class="ref-bar-value">{{ stage.Count }}</span>
          </div>
        }
      </div>
      <div class="ref-footer-action">
        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenAppNavItem('Report Gallery')">
          Open Report Gallery
        </button>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsAnalyticsSnapshotWidgetPartComponent extends ReferralsLiveWidgetPart<AnalyticsSnapshotWidgetData> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(ANALYTICS_SNAPSHOT_WIDGET_KEY, {
    Name: 'AnalyticsSnapshot',
    Title: 'Referral analytics snapshot',
    Description: 'Executive KPI summary and cascade funnel with 30d, 90d, and all-time period filters.',
    Icon: 'fa-solid fa-chart-pie',
    Wide: true,
    DefaultRowSpan: 4,
    Properties: [
      {
        name: 'period',
        type: 'string',
        required: false,
        description: 'Initial period window: 30d, 90d, or all.',
      },
    ],
    SettingsSchema: {
      type: 'object',
      title: 'Referral analytics snapshot',
      additionalProperties: false,
      properties: {
        period: {
          type: 'string',
          title: 'Default period',
          enum: ['30d', '90d', 'all'],
        },
      },
    },
  });

  protected readonly defaultTitle = 'Referral analytics snapshot';
  protected readonly defaultSizeClass = 'wide' as const;
  public readonly HeaderIcon = 'fa-solid fa-chart-pie';
  public readonly EmptyText = 'No referral analytics data available yet.';

  public SelectedPeriod: AnalyticsPeriodKey = 'all';
  private periodOverriddenByUser = false;

  public SetPeriod(period: AnalyticsPeriodKey): void {
    this.periodOverriddenByUser = true;
    this.SelectedPeriod = period;
    void this.loadContent();
  }

  protected override getConfigSignature(): string {
    if (!this.periodOverriddenByUser) {
      const configured = this.ReadTrimmedStringSetting('period');
      if (configured === '30d' || configured === '90d' || configured === 'all') {
        this.SelectedPeriod = configured;
      }
    }
    return this.SelectedPeriod;
  }

  protected async read(reader: ReferralsWidgetReader): Promise<AnalyticsSnapshotWidgetData | null> {
    return LoadAnalyticsSnapshotWidgetData(reader, this.SelectedPeriod);
  }
}

/**
 * Widget 7: Pending Professional Credential Verification Queue.
 */
@RegisterClass(BaseDashboardPart, CREDENTIAL_VERIFICATION_QUEUE_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-credential-verification-queue-widget-part',
  standalone: true,
  imports: [CommonModule, MJButtonDirective],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [REFERRALS_WIDGET_STYLES],
  template:
    REFERRALS_WIDGET_START +
    `
      <div class="ref-list">
        @for (item of data; track item.CredentialID) {
          <button
            type="button"
            class="ref-list-row"
            (click)="OpenProfessionalProfile(item.ProfessionalProfileID)"
          >
            <div class="ref-row-top">
              <span class="ref-row-title">{{ item.ProfileName }} — {{ item.CredentialCode }}</span>
              <span class="ref-badge" data-tone="warning">{{ item.VerificationStatus }}</span>
            </div>
            <div class="ref-row-meta">
              <span>{{ item.CredentialName }}</span>
              <span>Provider: {{ item.ProviderKey }}</span>
              @if (item.ExpiresAt) {
                <span>Exp: {{ item.ExpiresAt | date:'shortDate' }}</span>
              }
            </div>
          </button>
        }
      </div>
      <div class="ref-footer-action">
        <button type="button" mjButton Variant="outline" Size="sm" (click)="OpenAppNavItem('Directory & Pros')">
          Open Directory & Pros
        </button>
      </div>
    ` +
    REFERRALS_WIDGET_END,
})
export class ReferralsCredentialVerificationQueueWidgetPartComponent extends ReferralsLiveWidgetPart<CredentialVerificationWidgetItem[]> {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(CREDENTIAL_VERIFICATION_QUEUE_WIDGET_KEY, {
    Name: 'CredentialVerificationQueue',
    Title: 'Pending credential checks',
    Description: 'Review professional credentials awaiting verification and jump directly to each profile.',
    Icon: 'fa-solid fa-certificate',
    DefaultRowSpan: 3,
    Events: [
      {
        name: 'profileSelected',
        description: 'Fired when opening a professional profile.',
        parameters: [{ name: 'professionalProfileId', type: 'string', description: 'Selected professional profile ID.' }],
      },
    ],
  });

  protected readonly defaultTitle = 'Pending credential checks';
  protected readonly defaultSizeClass = 'md' as const;
  public readonly HeaderIcon = 'fa-solid fa-certificate';
  public readonly EmptyText = 'All professional credentials are verified.';

  protected async read(reader: ReferralsWidgetReader): Promise<CredentialVerificationWidgetItem[] | null> {
    const items = await LoadCredentialVerificationQueueWidgetData(reader);
    return items.length > 0 ? items : null;
  }
}

/**
 * Widget 8: Dashboard host adapter wrapping the existing `ReferralsFinderWidgetComponent`.
 */
@RegisterClass(BaseDashboardPart, REFERRALS_FINDER_WIDGET_KEY)
@Component({
  selector: 'mj-referrals-finder-dashboard-widget-part',
  standalone: true,
  imports: [CommonModule, ReferralsFinderWidgetComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  styles: [`
    :host {
      display: block;
      box-sizing: border-box;
      height: 100%;
      overflow: auto;
    }
  `],
  template: `
    <mj-referrals-finder
      [domain]="DomainSetting"
      [accent-color]="AccentColorSetting"
    ></mj-referrals-finder>
  `,
})
export class ReferralsFinderWidgetPartComponent extends ReferralsDashboardWidgetPartBase {
  public static readonly WidgetDiscoveryMetadata = DescribeReferralsWidget(REFERRALS_FINDER_WIDGET_KEY, {
    Name: 'ReferralsFinder',
    Title: 'Find a verified professional',
    Description: 'Search verified professionals by practice area and jurisdiction and submit a referral intake.',
    Icon: 'fa-solid fa-magnifying-glass',
    Wide: true,
    DefaultRowSpan: 5,
    Properties: [
      {
        name: 'domain',
        type: 'string',
        required: false,
        description: 'Domain vocabulary preset (e.g., Legal, Medical, Financial, Consulting).',
      },
      {
        name: 'accentColor',
        type: 'string',
        required: false,
        description: 'Optional CSS color token for the finder accent.',
      },
    ],
    SettingsSchema: {
      type: 'object',
      title: 'Find a verified professional',
      additionalProperties: false,
      properties: {
        domain: {
          type: 'string',
          title: 'Domain vocabulary',
        },
        accentColor: {
          type: 'string',
          title: 'Accent color token',
        },
      },
    },
  });

  protected readonly defaultTitle = 'Find a verified professional';
  protected readonly defaultSizeClass = 'wide' as const;
  public readonly HeaderIcon = 'fa-solid fa-magnifying-glass';

  public get DomainSetting(): string {
    return this.ReadTrimmedStringSetting('domain') ?? 'Legal';
  }

  public get AccentColorSetting(): string {
    return this.ReadTrimmedStringSetting('accentColor') ?? 'var(--mj-brand-primary)';
  }

  public override async loadContent(): Promise<void> {
    this.cdr?.markForCheck();
  }
}
