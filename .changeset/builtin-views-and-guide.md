---
"@mj-biz-apps/referrals-entities": minor
---

Add 5 Layer 2 built-in Data Explorer views under `metadata/user-views/.builtin-views.json` with paired read-only `UI`-role permissions in `metadata/resource-permissions/.builtin-views-permissions.json` and documentation in `docs/BUILT_IN_VIEWS.md`:

- **Referral Requests — Cascade Triage Board** (`Kanban` with SLA Tier swimlanes)
- **Referral Requests — Matter Operations & Conflict Console** (Master-Detail `Grid` with live `referrals-request-hero` Form Contribution)
- **Professional Profiles — Verified Specialist Directory** (`Cards` + Master-Detail Grid with live `referrals-profile-hero` Form Contribution)
- **Referral Assignments — Conflict & Cascade Conversion Matrix** (`Pivot` with Data Bars)
- **Practice Areas — Specialty Taxonomy Tree** (`Hierarchy` + Recursive Self-Hierarchy Grid)
