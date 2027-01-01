---
"@mj-biz-apps/referrals-entities": minor
---

Add explicit `primaryKey.ID` values to Referrals catalog and action-parameter metadata records (`practice-areas`, `jurisdictions`, `referral-tiers`, and `actions`) so `mj sync push --ci` is idempotent across fresh SQL Server and PostgreSQL deployments, and add dual-DBMS CI integration suite coverage.
