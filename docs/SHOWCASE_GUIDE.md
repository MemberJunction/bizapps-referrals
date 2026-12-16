# BizApps Referrals — International Cheese Federation (ICF) Showcase Guide

This public walkthrough demonstrates **MemberJunction BizApps Referrals** end-to-end using the **International Cheese Federation (ICF)** — connecting member creameries with vetted raw-milk export counsel, cold-chain auditors, PDO/AOP geographical indication attorneys, ISO-17025 dairy microbiology labs, and specialty cheese distributors.

Reproduce everything in this guide against any MemberJunction host running BizApps Referrals + BizApps Common:

```bash
pnpm run seed:showcase
pnpm run test:integration:live
```

---

## 1. Executive Story & Showcase Personas

When an alpine creamery faces an urgent US customs hold on a 24-month aged Comté shipment or a cold-chain temperature excursion on a transatlantic air route, hours matter. Managing Director **Claire Dubois** operates ICF's verified specialist referral network so every creamery request is conflict-screened, matched to jurisdiction-admitted specialists, and backed by enforceable SLA cascades.

| Persona | Email | Roles | Referrals Access |
|---|---|---|---|
| **Claire Dubois** | `claire.dubois@morecheese.org` | `Owner` (`Developer`, `UI`, `Integration`) | Full ops command, Pro Lead Inbox (linked specialist profile), escalation triage, Chief of Staff briefings |
| **Bianca Fonseca** | `bianca.fonseca@morecheese.org` | `UI` | Verified specialist reading ICF referral requests, credentials, and accepted assignments over GraphQL |
| **Catarina Silva** | `catarina.silva@morecheese.org` | `Form Respondent`, `Space Participant` | External persona — denied all Referrals requests, specialist profiles, and escalations over the GraphQL wire (`0` leaked rows) |

---

## 2. Ops Telemetry & Supply-Demand Gap Matrix

**Referrals → Ops Telemetry** gives association executives an instant real-time health readout: `6` total requests, `2` pending SLA offers, `3` accepted matters, `1.3` average cascade steps, `1` conflict rejection, `2` open escalations, and a Practice Area × Jurisdiction supply-demand matrix flagging `BALANCED` vs. `SURPLUS` specialist coverage.

![Ops Telemetry](./images/readme/01-referrals-ops-telemetry.png)

---

## 3. Guided Seeker Intake & Conflict Screening

**Referrals → Seeker Intake** lets seekers or staff describe a dairy trade matter, pick a practice area (`Raw-Milk Export & Customs Compliance`, `Cold-Chain Freight & Cave Logistics`, `PDO / AOP Geographical Indication Law`, `Dairy Microbiology & Starter-Culture Labs`, `Specialty Cheese Distributor Placement`), select a jurisdiction (`France INAO/AOP`, `Italy DOP`, `Switzerland AOC/FOAG`, `Wisconsin DATCP`, `Hokkaido MAFF`), attach `ConflictCheckParty` entities, and preview ranked matches immediately.

![Seeker Intake](./images/readme/02-referrals-seeker-intake.png)

---

## 4. Member Pro Lead Inbox — Live Incoming Offers

Because Claire Dubois's `ProfessionalProfile` (`ICF-EXP-2026-001`) is bound to her MJ user account, **Referrals → Pro Lead Inbox** displays her live readiness score, availability toggle, max concurrency controls (`2/8`), and her 2 active Priority Concierge offers:

1. **`ICF-REF-2026-001` (Cascade #1, Score `96.4`, Conflict Cleared)**: *Urgent US Customs Hold on 24-Month Aged Comté Raw-Milk Lot* from *Val d'Isère Alpine Creamery* (`Adverse: Alpine Bulk Importers LLC`).
2. **`ICF-REF-2026-006` (Cascade #2, Score `94.0`, Conflict Cleared)**: *Cross-Border Raw-Milk Labeling & AOP Dual-Certification Review* from *Appenzell Cellar Works* — auto-cascaded to Claire after Candidate #1 (**Marco Bellini**) was conflict-rejected against `Laiterie Jura Holding SA`.

![Pro Lead Inbox](./images/readme/03-referrals-pro-lead-inbox.png)

---

## 5. Verified Specialist Directory & Credential Verification

**Referrals → Directory & Pros** showcases all 6 verified ICF specialists with license numbers, green verified credential badges (`ICF-EXP-2026`, `IATA-CEIV-DAIRY`, `ISO-17025-DAIRY`, `EUIPO-GI-7712`, `ICF-MONG-2025`, `ICF-MA-2024`), active capacity (`2/8`, `4/5`), average response hours, ratings (`4.79★–4.95★`), and a live `Verification Queue (1)` for Marco Bellini's pending `WIPO-LISBON-2026` credential.

![Directory and Pros](./images/readme/04-referrals-directory-pros.png)

---

## 6. Escalation Console — SLA Warnings & Conflict Cascades

**Referrals → Escalations** groups active escalations by severity with countdown timers and one-click AI Advisor recommendations:

- **Level 2 (`SLABreach`, Acknowledged)**: `ICF-REF-2026-006` — documents the conflict rejection on `Laiterie Jura Holding SA` and automatic cascade to Claire Dubois.
- **Level 1 (`SLAWarning`, Open)**: `ICF-REF-2026-001` — raised at 60% of the 8-hour Priority Concierge SLA window with AI recommendation `ExtendSLA`.

![Escalation Console](./images/readme/05-referrals-escalations.png)

---

## 7. Reciprocity Scorecard & Report Gallery

**Referrals → Reciprocity** tracks quarterly give/receive network health across all 6 specialists (`90.8%` average acceptance rate, `2` SLA breaches, `$179,500` total attributed fees), led by **Astrid Lindqvist** (`Reciprocity Index 1.31`) and **Claire Dubois** (`1.285`, `2.4h` median response). **Report Gallery** complements this with SLA compliance buckets, cascade conversion funnels, and 5.0/5.0 seeker satisfaction ratings.

![Reciprocity Scorecard](./images/readme/06-referrals-reciprocity.png)

![Report Gallery](./images/readme/07-referrals-report-gallery.png)

---

## 8. Chief of Staff AI — Conversational Referral Concierge

BizApps Referrals binds 12 domain actions plus RLS-safe `Get Records` and `Get Record` to the **`Referrals`** Chief of Staff skill (`metadata/chief-of-staff-skills/.chief-of-staff-referrals-skill.json`).

### Sample Executive Prompts

1. *"Give me a concise executive briefing in markdown bullets of our International Cheese Federation (ICF) referral pipeline: list our routed urgent referrals (with request numbers), highlight our open SLA warning and conflict-rejected cascade, and identify the top-ranked specialist on the Q4 reciprocity scorecard. Do not modify any records."*
2. *"Which verified specialists have available capacity right now for a Raw-Milk Export customs matter in France or Switzerland?"*
3. *"Summarize our completed ICF referral outcomes and seeker satisfaction ratings from the last 30 days."*

![Chief of Staff AI Briefing](./images/readme/08-chief-of-staff-ai-referrals.png)

---

## 9. Live Integration Test Matrix

Run the end-to-end live verification suite against `MJAPI`:

```bash
pnpm run test:integration:live
```

| Check | Pillar | Assertion |
|---|---|---|
| `L1` | Intake CRUD | Creates temporary ICF `ReferralRequest` + `ConflictCheckParty`, verifies GraphQL readback |
| `L2` | Cascade CRUD | Routes `ReferralAssignment` with `MatchScore` & `ScoreBreakdownJSON`, verifies GraphQL readback |
| `L3` | Cleanup | Deletes all temporary live integration records cleanly |
| `R1` | Owner Wire Auth | Claire Dubois reads all 6 ICF referrals, 6 specialists, 3 escalations, and 7 credentials over GraphQL |
| `R2` | Specialist Wire Auth | Bianca Fonseca reads ICF requests and verified credentials over GraphQL |
| `R3` | External Wire Denial | Catarina Silva receives `0` leaked requests, `0` leaked profiles, and `0` leaked escalations |
| `AI1` | Live-LLM Chief of Staff | Executes real LLM Chief of Staff briefing grounded in 4/4 ICF Referrals facts with `0` DB mutations |
