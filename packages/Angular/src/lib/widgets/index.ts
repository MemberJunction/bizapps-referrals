import {
  ReferralsAnalyticsSnapshotWidgetPartComponent,
  ReferralsCredentialVerificationQueueWidgetPartComponent,
  ReferralsEscalationQueueWidgetPartComponent,
  ReferralsFinderWidgetPartComponent,
  ReferralsOpsKpiWidgetPartComponent,
  ReferralsPendingOffersWidgetPartComponent,
  ReferralsReciprocityLeaderboardWidgetPartComponent,
  ReferralsSupplyDemandGapsWidgetPartComponent,
} from './referrals-dashboard-widgets.component.js';

export * from './referrals-widget-reader.js';
export * from './referrals-widget-data.js';
export * from './referrals-widget-part-base.js';
export * from './referrals-dashboard-widgets.component.js';

/**
 * Retains all compiled BizApps Referrals `BaseDashboardPart` widget classes so
 * bundlers preserve their `@RegisterClass` side effects for Home and dashboards.
 */
export function LoadReferralsDashboardWidgetParts(): void {
  void ReferralsPendingOffersWidgetPartComponent;
  void ReferralsOpsKpiWidgetPartComponent;
  void ReferralsSupplyDemandGapsWidgetPartComponent;
  void ReferralsEscalationQueueWidgetPartComponent;
  void ReferralsReciprocityLeaderboardWidgetPartComponent;
  void ReferralsAnalyticsSnapshotWidgetPartComponent;
  void ReferralsCredentialVerificationQueueWidgetPartComponent;
  void ReferralsFinderWidgetPartComponent;
}
