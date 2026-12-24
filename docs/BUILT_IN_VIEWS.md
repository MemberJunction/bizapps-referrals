# BizApps Referrals — Built-In Views Guide

**BizApps Referrals** ships **5 tenant-agnostic Layer 2 built-in views** (`metadata/user-views/.builtin-views.json`) with paired read-only `UI` role permissions (`metadata/resource-permissions/.builtin-views-permissions.json`), equipping referral coordinators, compliance officers, and network directors with immediate Data Explorer operational consoles, live hero Form Contributions, and conversion analytics.

> **Platform Architecture & Governance:** See MemberJunction's **[Built-In Views Architecture & Governance Guide](https://github.com/MemberJunction/MJ/blob/next/guides/BUILT_IN_VIEWS_GUIDE.md)** (`guides/BUILT_IN_VIEWS_GUIDE.md`) for how Layer 1 (MJ Core), Layer 2 (BizApps), and Layer 3 (Tenant/Domain) views compose, sync, and enforce security.

---

## Built-In Views Catalog

| # | Entity | View Name | Modality | Interactive Features Enabled | Business Workflow / Question Answered | Stable View ID |
|---|---|---|---|---|---|---|
| 1 | `MJ_BizApps_Referrals: Referral Requests` | **Referral Requests — Cascade Triage Board** | `Kanban` | Non-cancelled filter, stage-ordered Kanban (`Draft` → `Exhausted`, collapsed `Completed`), `ReferralTier` swimlanes, `UrgencyLevel` priority chips, and max `EscalationLevel` summaries | Where does every active referral matter sit across the routing cascade by SLA tier, and which urgent or escalated matters need immediate triage? | `F85B19C1-7761-4107-BCE1-4FBE51AC702C` |
| 2 | `MJ_BizApps_Referrals: Referral Requests` | **Referral Requests — Matter Operations & Conflict Console** | `Grid` | Escalation-first sorting, urgency/status/escalation badges, Tabbed Master-Detail embedding the live `referrals-request-hero` `BaseFormPanel` contribution alongside `Referral Assignments`, `Conflict Check Parties`, `Referral Escalations`, and `Referral Outcomes` | For any referral matter, what is its live cascade state, which adverse parties are screened, what offers were made, and are there SLA escalations or reported fees? | `7FF3BD4E-76F0-448D-B168-55FBEC64F62A` |
| 3 | `MJ_BizApps_Referrals: Professional Profiles` | **Professional Profiles — Verified Specialist Directory** | `Cards` | Active specialist filter, `AvailabilityStatus`-grouped masonry Cards with `ReadinessScore` metric and `VerificationStatus` badges, plus Master-Detail Grid featuring the live `referrals-profile-hero` contribution, `Practice Areas`, `Jurisdictions`, `Credentials`, and `Availability Windows` | Which verified specialists are ready and available to take new referrals, and what credentials, bar standings, and capacity headroom do they hold? | `47C2DC93-7334-49DA-ABBC-742391DDD31B` |
| 4 | `MJ_BizApps_Referrals: Referral Assignments` | **Referral Assignments — Conflict & Cascade Conversion Matrix** | `Pivot` | `ConflictStatus` → `CascadeOrder` × `Status` Pivot with `databars` (`distinct-columns`), `check-warn-x` icons, `% of Row` conversion share, avg `MatchScore`, avg `ResponseHours`, and drill-down `GridState` | How do cascade offers convert across conflict screening outcomes and cascade depths, and how do match scores and response times vary? | `A7CC293D-9A41-40D0-8ECB-04AA20BA6916` |
| 5 | `MJ_BizApps_Referrals: Practice Areas` | **Practice Areas — Specialty Taxonomy Tree** | `Hierarchy` | Active left-to-right `Hierarchy` card tree (`ParentID`, `Category` subtitles, `IconClass` icons, depth=3) plus `Grid` Master-Detail (`self-hierarchy` sub-specialties, `Referral Requests`, and `Professional Practice Areas`) | How is the network's specialty taxonomy structured, and how do demand (`Referral Requests`) and supply (`Professional Practice Areas`) map to each branch? | `7E9951AD-4D14-4099-9DB4-4F9DDAD94971` |

---

## Stable Deep Links

Bookmark or link directly to any built-in Referrals view inside Explorer dashboards, SLA escalation alerts, or network operations guides:

- **Cascade Triage Board:** `/app/data-explorer/Data?entity=MJ_BizApps_Referrals%3A%20Referral%20Requests&viewId=F85B19C1-7761-4107-BCE1-4FBE51AC702C`
- **Matter Operations & Conflict Console:** `/app/data-explorer/Data?entity=MJ_BizApps_Referrals%3A%20Referral%20Requests&viewId=7FF3BD4E-76F0-448D-B168-55FBEC64F62A`
- **Verified Specialist Directory:** `/app/data-explorer/Data?entity=MJ_BizApps_Referrals%3A%20Professional%20Profiles&viewId=47C2DC93-7334-49DA-ABBC-742391DDD31B`
- **Conflict & Cascade Conversion Matrix:** `/app/data-explorer/Data?entity=MJ_BizApps_Referrals%3A%20Referral%20Assignments&viewId=A7CC293D-9A41-40D0-8ECB-04AA20BA6916`
- **Practice Areas Taxonomy Tree:** `/app/data-explorer/Data?entity=MJ_BizApps_Referrals%3A%20Practice%20Areas&viewId=7E9951AD-4D14-4099-9DB4-4F9DDAD94971`

---

## Security & Administrator Governance

All 5 views are owned by the platform `System` user (`not.set@nowhere.com`), marked `IsShared = true`, `IsDefault = false`, and `ApprovalStatus = Approved`, and shared read-only with the `UI` role via `MJ: Resource Permissions`.

- **Entity, Row-Level Security, and Field-Level Security Always Apply:** Sharing a view with the `UI` role never bypasses Referrals' entity permissions, conflict-confidentiality RLS filters, or Field-Level Security. Seekers, specialists, and operators only see matters, conflict parties, and profiles authorized for their role.
- **Turn Off Globally:** Administrators (`User.Type = 'Owner'`) can hide any built-in view by opening **Data Explorer → Configure View → Properties** and setting **`IsShared = false`**.
- **Restrict to Specific Roles:** Open **Configure View → Sharing** (`MJ: Resource Permissions`), revoke the `UI` role `View` grant, and grant `View` only to Referral Coordinator or Network Admin roles.
- **Customize Safely with `Save As`:** Open any built-in view, click **Save As** to create a team-owned copy with your custom filters, columns, or Master-Detail tabs, and optionally unshare the original built-in view so upgrades never overwrite your customizations.
