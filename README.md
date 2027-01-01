# MemberJunction BizApps Referrals

> **Verified professional directory, conflict-of-interest screening, and SLA-governed cascade routing — packaged as a MemberJunction Open App.**
> Turn manual referral lists into an auditable, multi-factor matching engine with live specialist availability, automated SLA escalations, reciprocity scorecards, and an AI Chief of Staff concierge.

![BizApps Referrals Ops Telemetry — International Cheese Federation Showcase](docs/images/readme/01-referrals-ops-telemetry.png)

> **Looking for the full functional & architectural walkthrough?** Read the public **[International Cheese Federation (More Cheese) Showcase Guide (`docs/SHOWCASE_GUIDE.md`)](docs/SHOWCASE_GUIDE.md)** — covering end-to-end seeker/specialist/ops journeys, conflict-rejection cascades, AI Chief of Staff prompts, GraphQL wire permissions, and the live integration test matrix. For Unified Inbox notification types, custom card behavior, and SLA escalation routing, see **[`docs/NOTIFICATIONS.md`](docs/NOTIFICATIONS.md)**.

---

## Why BizApps Referrals?

Professional associations, trade federations, bar associations, and specialty guilds routinely manage high-stakes referrals through spreadsheets or manual email chains — leading to missed SLAs, unscreened conflicts of interest, and uneven lead distribution.

**BizApps Referrals** replaces manual triage with a deterministic, explainable referral platform on [MemberJunction](https://github.com/MemberJunction/MJ):

- **Explainable multi-factor matching (`MatchingEngine`)**: Scores verified professionals across practice-area hierarchy, admitted jurisdictions, real-time capacity headroom, availability windows (`OnLeave`, `Paused`, `ReducedCapacity`), and historical SLA responsiveness — persisting transparent `ScoreBreakdownJSON`.
- **Conflict screening before disclosure**: Screens `ConflictCheckParty` records (`Adverse`, `Client`, `CoParty`, `RelatedEntity`) before sensitive matter details are shared, automatically advancing conflict-rejected offers to the next qualified candidate.
- **Deterministic SLA cascade & escalation**: Tracks response deadlines per `ReferralTier` (`Priority Concierge` 8h, `Standard` 24h, `Pro Bono` 48h), raises `SLAWarning` / `SLABreach` escalations with AI Advisor rationale, and auto-cascades expired offers.
- **Reciprocity & fee attribution**: Measures give/receive referral balance (`ReciprocitySnapshot`), acceptance rates, median response times, and reported outcome fees across your member network.
- **Chief of Staff AI native**: Ships an active `Referrals` skill for MemberJunction's Chief of Staff agent — surfacing urgent routed matters, open SLA warnings, conflict cascades, and top reciprocity leaders inline with zero mutations.

---

## Visual Feature Tour (International Cheese Federation Showcase)

All screenshots below are rendered live from the MemberJunction host using our self-contained **International Cheese Federation (ICF)** showcase seed (`pnpm run seed:showcase`).

### 1. Guided Seeker Intake & Conflict Screening
Capture structured matter details, practice area, jurisdiction, urgency, SLA tier, and adverse conflict parties with instant live match previews.

![BizApps Referrals Seeker Intake](docs/images/readme/02-referrals-seeker-intake.png)

### 2. Member Pro Lead Inbox — Live SLA Offers & Readiness Controls
Specialists manage their availability status, concurrency limits, and availability windows while reviewing incoming cascade offers (`Score`, conflict clearance, SLA countdown) to Accept, Decline, or Flag Conflict in one click.

![BizApps Referrals Pro Lead Inbox](docs/images/readme/03-referrals-pro-lead-inbox.png)

### 3. Verified Directory & Specialist Credentials
Browse verified specialists by practice area, jurisdiction, availability, and license standing, complete with verified credential badges (`ICF-EXP-2026`, `IATA-CEIV-DAIRY`, `ISO-17025-DAIRY`) and a pending credential verification queue.

![BizApps Referrals Verified Directory and Specialists](docs/images/readme/04-referrals-directory-pros.png)

### 4. Escalation Console — SLA Warnings & Conflict Cascades
Triage Level 1 `SLAWarning` and Level 2 `SLABreach` escalations with countdown badges, conflict-cascade audit notes, and one-click AI Advisor recommendations (`ExtendSLA`, `ReassignNextCandidate`).

![BizApps Referrals Escalation Console](docs/images/readme/05-referrals-escalations.png)

### 5. Reciprocity Scorecard & Report Gallery
Track quarterly give/receive reciprocity indexes, readiness scores, acceptance rates, median SLA compliance, cascade conversion funnels, and attributed fees across every specialist and practice area.

![BizApps Referrals Reciprocity Scorecard](docs/images/readme/06-referrals-reciprocity.png)

![BizApps Referrals Report Gallery](docs/images/readme/07-referrals-report-gallery.png)

### 6. Chief of Staff AI — Conversational Referral Operations
Ask `@Chief of Staff` for a live executive briefing on routed urgent matters, open SLA warnings, conflict cascades, and Q4 reciprocity leaders — grounded directly in RLS-enforced Referrals entities.

![BizApps Referrals Chief of Staff AI Executive Briefing](docs/images/readme/08-chief-of-staff-ai-referrals.png)

---

## Architecture

```mermaid
flowchart LR
    Intake["Seeker Matter Intake (SubmitReferralIntakeAction)"] --> Conflict["Conflict Screening (ConflictScreeningService)"]
    Conflict --> Match["Multi-Factor Scoring (MatchingEngine)"]
    Match --> Route["SLA Cascade Assignment (RouteReferralAction)"]
    Route -->|Accepted| Engaged["Active Engagement & Outcome Attribution"]
    Route -->|Declined or ConflictRejected| Cascade["Auto-Cascade Next Candidate (RespondToReferralAction)"]
    Route -->|SLA Warning or Breach| Escalate["Escalation Console & AI Advisor (EvaluateEscalationsAction)"]
    Escalate --> Cascade
    Engaged --> Reciprocity["Reciprocity Scorecard & Report Gallery"]
```

---

## Quick Start & Installation

### Install as a MemberJunction Open App

```bash
mj app install https://github.com/MemberJunction/bizapps-referrals
```

This resolves dependencies (`bizapps-common`, `bizapps-tasks`), deploys all 15 tables in `__mj_BizAppsReferrals` via dual-dialect SQL Server & PostgreSQL Skyway migrations, syncs taxonomy/tier/action/Chief of Staff metadata, and registers the server and Angular packages.

### Seed the More Cheese Showcase, Run Live Tests & Refresh Screenshots

```bash
# 1. Seed the idempotent International Cheese Federation (ICF) dataset
pnpm run seed:showcase

# 2. Run live CRUD + multi-persona GraphQL wire permissions + Chief of Staff LLM tests
pnpm run test:integration:live

# 3. Refresh all 8 HiDPI marketing screenshots against a running MJExplorer host
MJ_EXPLORER_URL=http://localhost:4207 pnpm run screenshots:refresh
```

---

## Development & Testing

```bash
pnpm install        # Install workspace dependencies
pnpm run build      # Build all @mj-biz-apps/referrals-* packages (Turborepo)
pnpm test           # Run all package unit tests (Vitest)
```

### Repository Layout

| Path | Package / Purpose |
|---|---|
| `packages/Entities/` | `@mj-biz-apps/referrals-entities` — CodeGen entity subclasses, Zod schemas, `ReferralsEngineBase` |
| `packages/Core/` | `@mj-biz-apps/referrals-core` — `MatchingEngine`, `ConflictScreeningService`, `CascadeRoutingService`, `CapacityReadinessService`, `ReferralTelemetry` |
| `packages/EntitiesServer/` | `@mj-biz-apps/referrals-entities-server` — Authoritative server entity hooks |
| `packages/Actions/` | `@mj-biz-apps/referrals-actions` — 12 Referrals actions + Chief of Staff skill verification tests |
| `packages/Server/` | `@mj-biz-apps/referrals-server` — Server bootstrap & GraphQL resolvers |
| `packages/Angular/` | `@mj-biz-apps/referrals-ng` — 7-tab Angular workspace (`Seeker Intake`, `Pro Lead Inbox`, `Ops Telemetry`, `Report Gallery`, `Directory & Pros`, `Escalations`, `Reciprocity`) |
| `migrations/` & `migrations-pg/` | Dual-dialect Skyway SQL migrations for `__mj_BizAppsReferrals` |
| `metadata/` | Declarative `mj-sync` metadata (tiers, practice areas, jurisdictions, actions, prompts, Chief of Staff `Referrals` skill) |
| `scripts/seed-more-cheese-referrals.mjs` | Self-contained idempotent ICF showcase seeder (`pnpm run seed:showcase`) |
| `scripts/capture-readme-screenshots.mjs` | Automated Playwright HiDPI screenshot pipeline (`pnpm run screenshots:refresh`) |
| `test-harnesses/integration-live.mjs` | Live CRUD + GraphQL wire permissions + Chief of Staff LLM suite (`pnpm run test:integration:live`) |
| `docs/SHOWCASE_GUIDE.md` | Full ICF functional, AI, security, and architectural walkthrough |
| `docs/README_SCREENSHOTS_PLAYBOOK.md` | Reproducible playbook for refreshing README screenshots |

## Further Reading

- **[Built-In Views Guide (`docs/BUILT_IN_VIEWS.md`)](docs/BUILT_IN_VIEWS.md)** — Layer 2 Data Explorer views catalog, deep links, and admin governance
- **[Showcase Guide (`docs/SHOWCASE_GUIDE.md`)](docs/SHOWCASE_GUIDE.md)** — Complete International Cheese Federation walkthrough
- **[README Screenshots Playbook (`docs/README_SCREENSHOTS_PLAYBOOK.md`)](docs/README_SCREENSHOTS_PLAYBOOK.md)** — Reproducible screenshot refresh guide
- **[MemberJunction Platform](https://github.com/MemberJunction/MJ)** — Open App specification and CLI
