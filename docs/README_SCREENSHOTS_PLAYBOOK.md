# README Screenshots Playbook — BizApps Referrals

Reproducible instructions for seeding the public-safe **International Cheese Federation (ICF / More Cheese)** showcase dataset, running live CRUD / GraphQL wire / Chief of Staff verification, and refreshing all 8 HiDPI (`1440×900 @2x`) marketing screenshots used in [`README.md`](../README.md) and [`docs/SHOWCASE_GUIDE.md`](./SHOWCASE_GUIDE.md).

## Public-Cleanliness Rules

- Authenticate `MJExplorer` as **Claire Dubois** (`claire.dubois@morecheese.org`, avatar `CD`, Managing Director of the International Cheese Federation).
- Zero proprietary or personal emails, names, or strings may appear anywhere in seed data, prompts, screenshots, or documentation.
- Every PNG must be visually inspected via an image viewer / `read_file`, show **0 console errors**, and remain under **500 KB**.

## Step 1 — Seed the Idempotent ICF Showcase Dataset

```bash
pnpm run seed:showcase
```

Runs [`scripts/seed-more-cheese-referrals.mjs`](../scripts/seed-more-cheese-referrals.mjs) with deterministic UUIDs:
- **5 ICF Dairy & Trade Practice Areas** (`ICF_RAW_MILK_EXPORT`, `ICF_COLD_CHAIN`, `ICF_PDO_LAW`, `ICF_DAIRY_LAB`, `ICF_DISTRIBUTOR`) and **5 International Jurisdictions** (`EU-FR`, `EU-IT`, `CH-FED`, `US-WI`, `JP-HOK`).
- **6 Verified ICF Specialists** (**Claire Dubois**, **Bianca Fonseca**, **Marco Bellini**, **Haruto Yamamoto**, **Astrid Lindqvist**, **Henri Moreau**) with practice proficiencies, jurisdiction admissions, verified/pending credentials, and availability windows.
- **6 Multi-Step Cascade Referral Requests** (`ICF-REF-2026-001` through `ICF-REF-2026-006`) covering `Routed`, `Accepted`, `InProgress`, and `Completed` states, including 2 adverse `ConflictCheckParty` records (`Laiterie Jura Holding SA` triggering a `ConflictRejected` auto-cascade), 8 `ReferralAssignment` offers with `ScoreBreakdownJSON`, 3 `ReferralEscalation` events (`Open`, `Acknowledged`, `Resolved`), 2 `ReferralOutcome` records (`$11,850` attributed fees), 2 five-star `ReferralFeedback` reviews, and 6 Q4 2026 `ReciprocitySnapshot` scorecards.

## Step 2 — Run Live Integration Tests

```bash
pnpm run test:integration:live
```

Verifies live CRUD (`L1`–`L3`), multi-persona GraphQL wire permissions (`R1`–`R3` across Claire Dubois, Bianca Fonseca, and external user Catarina Silva with `0` leaked rows), and live-LLM Chief of Staff `Referrals` skill grounding (`AI1`) with `0` mutations.

## Step 3 — Refresh HiDPI Screenshots

```bash
# Refresh all 8 screenshots
MJ_EXPLORER_URL=http://localhost:4207 pnpm run screenshots:refresh

# Refresh specific shots only
MJ_EXPLORER_URL=http://localhost:4207 pnpm run screenshots:refresh -- --only 1,3,5
```

## Shot Manifest

| # | Output File | Surface |
|---|---|---|
| 1 | `docs/images/readme/01-referrals-ops-telemetry.png` | **Ops Telemetry** (Hero KPIs, cascade throughput & SLA compliance) |
| 2 | `docs/images/readme/02-referrals-seeker-intake.png` | **Seeker Intake** (Guided matching & conflict screening) |
| 3 | `docs/images/readme/03-referrals-pro-lead-inbox.png` | **Pro Lead Inbox** (Claire Dubois's live incoming offers & SLA timers) |
| 4 | `docs/images/readme/04-referrals-directory-pros.png` | **Directory & Pros** (Verified ICF specialists, credentials & capacity) |
| 5 | `docs/images/readme/05-referrals-escalations.png` | **Escalations** (Open SLA warning, acknowledged conflict cascade & AI rationale) |
| 6 | `docs/images/readme/06-referrals-reciprocity.png` | **Reciprocity** (Q4 give/receive balance & attributed fee scorecard) |
| 7 | `docs/images/readme/07-referrals-report-gallery.png` | **Report Gallery** (Referral conversion & outcome analytics) |
| 8 | `docs/images/readme/08-chief-of-staff-ai-referrals.png` | **Chief of Staff AI** (Grounded live ICF referral & SLA briefing) |
