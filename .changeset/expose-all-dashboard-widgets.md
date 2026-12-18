---
"@mj-biz-apps/referrals-ng": minor
---

Expose 8 compiled Referrals dashboard and Home widgets (`BaseDashboardPart` subclasses with `WidgetDiscoveryMetadata`, `MJ: Components` metadata entries, `LoadReferralsDashboardWidgetParts()` retention helper, and unit tests):

- `PendingOffers` (`BizAppsReferrals.PendingOffersWidget`) — signed-in professional's pending SLA offers
- `OpsKpis` (`BizAppsReferrals.OpsKpiWidget`) — referral ops KPI strip
- `SupplyDemandGaps` (`BizAppsReferrals.SupplyDemandGapsWidget`) — practice area × jurisdiction coverage gaps
- `EscalationQueue` (`BizAppsReferrals.EscalationQueueWidget`) — open & acknowledged SLA escalations
- `ReciprocityLeaderboard` (`BizAppsReferrals.ReciprocityLeaderboardWidget`) — quarterly reciprocity scorecard
- `AnalyticsSnapshot` (`BizAppsReferrals.AnalyticsSnapshotWidget`) — period-filtered KPIs and cascade funnel
- `CredentialVerificationQueue` (`BizAppsReferrals.CredentialVerificationQueueWidget`) — pending professional credential checks
- `ReferralsFinder` (`BizAppsReferrals.ReferralsFinderWidget`) — embedded verified professional finder
