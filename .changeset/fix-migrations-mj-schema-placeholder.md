---
'@mj-biz-apps/referrals-entities': minor
---

Use `${mjSchema}` placeholder instead of `${flyway:defaultSchema}` for core `__mj` table references across Referrals migrations so fresh `mj app install` under `__mj_BizAppsReferrals` succeeds.
