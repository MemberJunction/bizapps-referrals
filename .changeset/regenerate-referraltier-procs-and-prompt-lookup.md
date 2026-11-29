---
'@mj-biz-apps/referrals-entities': minor
---

Regenerate Wave 3 views, CRUD stored procedures (`vwReferralTiers`, `spCreateReferralTier`, `spUpdateReferralTier`, and companion Wave 3 entities), and missing `EntityField` / `EntityUniqueKey` / `EntityFieldValue` / `EntityRelationship` metadata via `V202611281915`, and replace the unescaped `&` in the `Referrals Triage & Concierge` agent prompt `@lookup:` with a deterministic ID lookup (`@lookup:MJ: AI Prompts.ID=A4000001-0000-0000-0000-000000000001`).
