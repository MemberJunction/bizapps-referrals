---
"@mj-biz-apps/referrals-entities": patch
"@mj-biz-apps/referrals-actions": patch
"@mj-biz-apps/referrals-ng": patch
---

Add missing `MJ: Entity Permissions` (`Developer`, `Integration`, `UI`) for `MJ_BizApps_Referrals: Professional Credentials` in `metadata/entities/.entities.json`, bind `Get Records` and `Get Record` core read actions to the Chief of Staff `Referrals` skill, and fix `Pro Lead Inbox` `.lead-item` flex-column wrapping so cascade offer cards no longer clip horizontally.
