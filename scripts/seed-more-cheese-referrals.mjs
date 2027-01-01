#!/usr/bin/env node
/**
 * Self-contained, idempotent More Cheese (International Cheese Federation) showcase seeder
 * for MemberJunction BizApps Referrals.
 *
 * Seeds verified ICF dairy/export/cold-chain/lab/PDO specialists, credentials, availability
 * windows, multi-step cascade referrals, conflict parties, SLA escalations, outcomes,
 * seeker feedback, and reciprocity scorecards.
 *
 * Safe to run repeatedly (deterministic UUIDs + upsert). 100% public-safe ICF data.
 */
import { readFileSync, existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';

const __dirname = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(__dirname, '..');

function loadEnv() {
  for (const cand of [
    process.env.MJ_ENV_FILE,
    join(REPO_ROOT, '.env'),
    resolve(REPO_ROOT, '..', '.env'),
    resolve(REPO_ROOT, '..', 'MJ', '.env'),
  ].filter(Boolean)) {
    if (!existsSync(cand)) continue;
    for (const rawLine of readFileSync(cand, 'utf8').split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith('#')) continue;
      const eq = line.indexOf('=');
      if (eq < 1) continue;
      const k = line.slice(0, eq).trim();
      let v = line.slice(eq + 1).trim();
      if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1);
      if (!(k in process.env)) process.env[k] = v;
    }
    break;
  }
}

loadEnv();

const req = createRequire(import.meta.url);
function resolvePkg(name) {
  for (const base of [
    REPO_ROOT,
    resolve(REPO_ROOT, 'packages', 'Server'),
    resolve(REPO_ROOT, '..'),
    resolve(REPO_ROOT, '..', 'MJ'),
    resolve(REPO_ROOT, '..', 'MJ', 'packages', 'MJAPI'),
  ]) {
    try { return req.resolve(name, { paths: [base] }); } catch { /* next */ }
  }
  throw new Error(`Unable to resolve package '${name}'. Run inside a MemberJunction workspace.`);
}
const importPkg = (name) => import(pathToFileURL(resolvePkg(name)).href);

const makeUuid = (prefix, seq) => `${prefix}-1CF0-4000-8000-${String(seq).padStart(12, '0')}`;
const hoursFromNow = (h) => new Date(Date.now() + h * 3600_000);
const daysAgo = (d, extraH = 0) => new Date(Date.now() - d * 86_400_000 + extraH * 3600_000);
const daysFromNow = (d) => new Date(Date.now() + d * 86_400_000);

const IDS = {
  // Practice areas
  PA_EXPORT: makeUuid('60AA0001', 1),
  PA_COLDCHAIN: makeUuid('60AA0001', 2),
  PA_PDO: makeUuid('60AA0001', 3),
  PA_LAB: makeUuid('60AA0001', 4),
  PA_DISTRIB: makeUuid('60AA0001', 5),
  // Jurisdictions
  JUR_FR: makeUuid('60AA0002', 1),
  JUR_IT: makeUuid('60AA0002', 2),
  JUR_CH: makeUuid('60AA0002', 3),
  JUR_WI: makeUuid('60AA0002', 4),
  JUR_JP: makeUuid('60AA0002', 5),
  // Professionals
  PRO_CLAIRE: makeUuid('60AA0003', 1),
  PRO_BIANCA: makeUuid('60AA0003', 2),
  PRO_MARCO: makeUuid('60AA0003', 3),
  PRO_HARUTO: makeUuid('60AA0003', 4),
  PRO_ASTRID: makeUuid('60AA0003', 5),
  PRO_HENRI: makeUuid('60AA0003', 6),
  // Requests
  REQ_1: makeUuid('60AA0007', 1),
  REQ_2: makeUuid('60AA0007', 2),
  REQ_3: makeUuid('60AA0007', 3),
  REQ_4: makeUuid('60AA0007', 4),
  REQ_5: makeUuid('60AA0007', 5),
  REQ_6: makeUuid('60AA0007', 6),
  // Assignments
  ASN_1A: makeUuid('60AA0008', 1),
  ASN_2A: makeUuid('60AA0008', 2),
  ASN_2B: makeUuid('60AA0008', 3),
  ASN_3A: makeUuid('60AA0008', 4),
  ASN_4A: makeUuid('60AA0008', 5),
  ASN_5A: makeUuid('60AA0008', 6),
  ASN_6A: makeUuid('60AA0008', 7),
  ASN_6B: makeUuid('60AA0008', 8),
};

async function upsertById(provider, rv, user, entityName, id, fields) {
  const existing = await rv.RunView({ EntityName: entityName, ExtraFilter: `ID = '${id}'`, Fields: ['ID'], ResultType: 'simple' }, user);
  const entity = await provider.GetEntityObject(entityName, user);
  if (existing.Success && existing.Results.length > 0) {
    const { CompositeKey } = await importPkg('@memberjunction/core');
    await entity.InnerLoad(new CompositeKey([{ FieldName: 'ID', Value: id }]));
  } else {
    entity.NewRecord();
    entity.Set('ID', id);
  }
  for (const [k, v] of Object.entries(fields)) entity.Set(k, v);
  if (!(await entity.Save())) {
    throw new Error(`Failed saving ${entityName} (${id}): ${entity.LatestResult?.CompleteMessage ?? 'unknown error'}`);
  }
  return entity;
}

async function connect() {
  const sqlMod = await importPkg('mssql');
  const sql = sqlMod.default ?? sqlMod;
  const pool = await new sql.ConnectionPool({
    server: process.env.DB_HOST ?? 'localhost',
    port: Number(process.env.DB_PORT ?? 1433),
    database: process.env.DB_DATABASE,
    user: process.env.DB_USERNAME,
    password: process.env.DB_PASSWORD,
    options: { trustServerCertificate: true, encrypt: false },
    pool: { max: 10, min: 1 },
    requestTimeout: 60_000,
  }).connect();

  try { await importPkg('@mj-biz-apps/referrals-entities'); } catch { /* optional */ }
  try { await importPkg('@mj-biz-apps/common-entities'); } catch { /* optional */ }

  const { setupSQLServerClient, SQLServerProviderConfigData, UserCache } = await importPkg('@memberjunction/sqlserver-dataprovider');
  const provider = await setupSQLServerClient(new SQLServerProviderConfigData(pool, process.env.MJ_CORE_SCHEMA ?? '__mj'));
  await UserCache.Instance.Refresh(provider);
  return { provider, pool, users: UserCache.Users, close: () => pool.close() };
}

async function main() {
  console.log(`\n=== Seeding More Cheese (ICF) Showcase for BizApps Referrals (DB=${process.env.DB_DATABASE}) ===\n`);
  const rt = await connect();

  try {
    const { RunView } = await importPkg('@memberjunction/core');
    const provider = rt.provider;
    const rv = RunView.FromMetadataProvider(provider);
    const systemUser =
      rt.users.find((u) => u?.Name?.trim().toLowerCase() === 'system') ??
      rt.users.find((u) => u?.Type?.trim().toLowerCase() === 'owner') ??
      rt.users[0];
    const userByEmail = new Map(rt.users.filter((u) => u?.Email).map((u) => [u.Email.toLowerCase(), u]));
    const upsert = (e, id, f) => upsertById(provider, rv, systemUser, e, id, f);

    // Resolve Referral Tiers
    const tierRes = await rv.RunView({ EntityName: 'MJ_BizApps_Referrals: Referral Tiers', Fields: ['ID', 'Code'], ResultType: 'simple' }, systemUser);
    const tierByCode = new Map((tierRes.Results ?? []).map((t) => [t.Code, t.ID]));
    const standardTierId = tierByCode.get('STANDARD') ?? tierRes.Results?.[0]?.ID;
    const priorityTierId = tierByCode.get('PRIORITY') ?? standardTierId;
    const proBonoTierId = tierByCode.get('PRO_BONO') ?? standardTierId;
    if (!standardTierId) throw new Error('Referral Tiers metadata must be synced before seeding');

    // Look up ICF People & Organizations if already seeded
    const [peopleRes, orgsRes] = await rv.RunViews([
      { EntityName: 'MJ_BizApps_Common: People', ExtraFilter: "Email LIKE '%@morecheese.org'", Fields: ['ID', 'Email'], ResultType: 'simple' },
      { EntityName: 'MJ_BizApps_Common: Organizations', Fields: ['ID', 'Name'], ResultType: 'simple' },
    ], systemUser);
    const personByEmail = new Map((peopleRes.Results ?? []).map((p) => [String(p.Email).toLowerCase(), p.ID]));
    const orgByName = new Map((orgsRes.Results ?? []).map((o) => [o.Name, o.ID]));

    // 1. Seed ICF Practice Areas
    const practiceAreas = [
      { id: IDS.PA_EXPORT, name: 'Raw-Milk Export & Customs Compliance', code: 'ICF_RAW_MILK_EXPORT', cat: 'Artisan Dairy & Trade', desc: 'FDA 60-day aging compliance, EU/US veterinary certificates, and customs hold resolution for artisan raw-milk cheeses.', icon: 'fa-solid fa-ship', rank: 1 },
      { id: IDS.PA_COLDCHAIN, name: 'Cold-Chain Freight & Cave Logistics', code: 'ICF_COLD_CHAIN', cat: 'Artisan Dairy & Trade', desc: 'Continuous 2C-6C refrigerated air/sea freight, telemetry excursion audits, and ripening cellar engineering.', icon: 'fa-solid fa-snowflake', rank: 2 },
      { id: IDS.PA_PDO, name: 'PDO / AOP Geographical Indication Law', code: 'ICF_PDO_LAW', cat: 'Artisan Dairy & Trade', desc: 'Protected Designation of Origin registrations, consortium cahier des charges compliance, and trademark defense.', icon: 'fa-solid fa-certificate', rank: 3 },
      { id: IDS.PA_LAB, name: 'Dairy Microbiology & Starter-Culture Labs', code: 'ICF_DAIRY_LAB', cat: 'Artisan Dairy & Trade', desc: 'Heirloom starter-culture diagnostics, bacteriophage mitigation, listeria environmental monitoring, and pH validation.', icon: 'fa-solid fa-flask', rank: 4 },
      { id: IDS.PA_DISTRIB, name: 'Specialty Cheese Distributor Placement', code: 'ICF_DISTRIBUTOR', cat: 'Artisan Dairy & Trade', desc: 'Regional cold-storage wholesale placement, specialty monger introductions, and seasonal allocation brokerage.', icon: 'fa-solid fa-store', rank: 5 },
    ];
    for (const p of practiceAreas) {
      await upsert('MJ_BizApps_Referrals: Practice Areas', p.id, {
        Name: p.name, Code: p.code, Category: p.cat, Description: p.desc, IconClass: p.icon, DisplayRank: p.rank, IsActive: true,
      });
    }

    // 2. Seed ICF Jurisdictions
    const jurisdictions = [
      { id: IDS.JUR_FR, name: 'France (INAO / AOP)', code: 'EU-FR', type: 'Country', cc: 'FR', sp: null },
      { id: IDS.JUR_IT, name: 'Italy (DOP Consortium)', code: 'EU-IT', type: 'Country', cc: 'IT', sp: null },
      { id: IDS.JUR_CH, name: 'Switzerland (AOC / FOAG)', code: 'CH-FED', type: 'Federal', cc: 'CH', sp: null },
      { id: IDS.JUR_WI, name: 'Wisconsin (DATCP)', code: 'US-WI', type: 'State', cc: 'US', sp: 'WI' },
      { id: IDS.JUR_JP, name: 'Hokkaido (MAFF Dairy)', code: 'JP-HOK', type: 'Province', cc: 'JP', sp: '01' },
    ];
    for (const j of jurisdictions) {
      await upsert('MJ_BizApps_Referrals: Jurisdictions', j.id, {
        Name: j.name, Code: j.code, JurisdictionType: j.type, CountryCode: j.cc, StateProvinceCode: j.sp, IsActive: true,
      });
    }

    // 3. Seed 6 Verified ICF Specialists (Claire Dubois linked to presenter UserID for Pro Lead Inbox!)
    const pros = [
      {
        id: IDS.PRO_CLAIRE, name: 'Claire Dubois', firm: 'ICF Regulatory & Export Advisory',
        email: 'claire.dubois@morecheese.org', phone: '+41 22 555 0101', license: 'ICF-EXP-2026-001',
        ver: 'Verified', avail: 'Available', years: 16, langs: 'English, French', minR: 260, maxR: 380,
        proBono: true, active: 2, maxC: 8, avgH: 2.4, rating: 4.95, acc: 18, comp: 16,
        bio: 'Managing Director & senior raw-milk export regulatory specialist advising alpine cooperatives on EU/US customs clearance and 60-day aging audits.',
        pas: [{ pa: IDS.PA_EXPORT, lvl: 'Primary', y: 16, prim: true }, { pa: IDS.PA_PDO, lvl: 'Standard', y: 11, prim: false }],
        jurs: [{ jur: IDS.JUR_FR, lic: 'INAO-FR-8841', yr: 2012, prim: true }, { jur: IDS.JUR_CH, lic: 'FOAG-CH-2219', yr: 2015, prim: false }],
        creds: [{ code: 'ICF-EXP-2026', name: 'ICF Certified Raw-Milk Export Counsel', issuer: 'International Cheese Federation', status: 'Verified', prim: true }],
      },
      {
        id: IDS.PRO_BIANCA, name: 'Bianca Fonseca', firm: 'Iberian Cold-Chain & Customs Partners',
        email: 'bianca.fonseca@morecheese.org', phone: '+34 91 555 0144', license: 'ICF-CCL-2026-014',
        ver: 'Verified', avail: 'Available', years: 12, langs: 'English, Spanish, Portuguese', minR: 220, maxR: 340,
        proBono: false, active: 3, maxC: 7, avgH: 3.1, rating: 4.88, acc: 15, comp: 13,
        bio: 'Cold-chain freight auditor and refrigerated air/sea compliance specialist for transatlantic artisan cheese shipments.',
        pas: [{ pa: IDS.PA_COLDCHAIN, lvl: 'Primary', y: 12, prim: true }, { pa: IDS.PA_EXPORT, lvl: 'Standard', y: 8, prim: false }],
        jurs: [{ jur: IDS.JUR_FR, lic: 'EU-CCL-4410', yr: 2016, prim: true }, { jur: IDS.JUR_WI, lic: 'US-FDA-9012', yr: 2019, prim: false }],
        creds: [{ code: 'IATA-CEIV-DAIRY', name: 'IATA Cold-Chain Dairy Telemetry Auditor', issuer: 'ICF Cold-Chain Board', status: 'Verified', prim: true }],
      },
      {
        id: IDS.PRO_MARCO, name: 'Marco Bellini', firm: 'Parma DOP & GI Legal Collective',
        email: 'marco.bellini@morecheese.org', phone: '+39 0521 555 019', license: 'ICF-PDO-2026-009',
        ver: 'Verified', avail: 'Available', years: 19, langs: 'Italian, English, French', minR: 290, maxR: 420,
        proBono: true, active: 2, maxC: 6, avgH: 4.2, rating: 4.92, acc: 14, comp: 12,
        bio: 'Geographical indication attorney defending Parmigiano, Comté, and Roquefort consortium trademarks across 28 jurisdictions.',
        pas: [{ pa: IDS.PA_PDO, lvl: 'Primary', y: 19, prim: true }, { pa: IDS.PA_EXPORT, lvl: 'Standard', y: 10, prim: false }],
        jurs: [{ jur: IDS.JUR_IT, lic: 'DOP-IT-7712', yr: 2009, prim: true }, { jur: IDS.JUR_FR, lic: 'INAO-EU-3019', yr: 2014, prim: false }],
        creds: [
          { code: 'EUIPO-GI-7712', name: 'EUIPO Registered GI Representative', issuer: 'European GI Registry', status: 'Verified', prim: true },
          { code: 'WIPO-LISBON-2026', name: 'Lisbon Appellation Renewal Specialist', issuer: 'WIPO', status: 'Pending', prim: false },
        ],
      },
      {
        id: IDS.PRO_HARUTO, name: 'Haruto Yamamoto', firm: 'Hokkaido Dairy Microbiology Lab',
        email: 'haruto.yamamoto@morecheese.org', phone: '+81 11 555 0177', license: 'ICF-LAB-2026-031',
        ver: 'Verified', avail: 'Limited', years: 14, langs: 'Japanese, English', minR: 240, maxR: 350,
        proBono: false, active: 4, maxC: 5, avgH: 5.5, rating: 4.85, acc: 11, comp: 10,
        bio: 'ISO-17025 dairy microbiologist specializing in heirloom starter-culture preservation, phage resistance, and raw-milk safety panels.',
        pas: [{ pa: IDS.PA_LAB, lvl: 'Primary', y: 14, prim: true }],
        jurs: [{ jur: IDS.JUR_JP, lic: 'MAFF-LAB-5102', yr: 2013, prim: true }, { jur: IDS.JUR_WI, lic: 'DATCP-ISO-889', yr: 2020, prim: false }],
        creds: [{ code: 'ISO-17025-DAIRY', name: 'ISO/IEC 17025 Dairy Lab Lead Assessor', issuer: 'ICF Standards Council', status: 'Verified', prim: true }],
      },
      {
        id: IDS.PRO_ASTRID, name: 'Astrid Lindqvist', firm: 'Nordic Specialty Distributor Network',
        email: 'astrid.lindqvist@morecheese.org', phone: '+46 8 555 0162', license: 'ICF-DST-2026-022',
        ver: 'Verified', avail: 'Available', years: 11, langs: 'Swedish, English, German', minR: 195, maxR: 295,
        proBono: true, active: 1, maxC: 8, avgH: 6.0, rating: 4.79, acc: 12, comp: 11,
        bio: 'Connects boutique alpine and farmhouse creameries with temperature-controlled European and North American specialty mongers.',
        pas: [{ pa: IDS.PA_DISTRIB, lvl: 'Primary', y: 11, prim: true }, { pa: IDS.PA_COLDCHAIN, lvl: 'Emerging', y: 4, prim: false }],
        jurs: [{ jur: IDS.JUR_CH, lic: 'EU-DST-6120', yr: 2017, prim: true }, { jur: IDS.JUR_WI, lic: 'US-WHL-3341', yr: 2021, prim: false }],
        creds: [{ code: 'ICF-MONG-2025', name: 'Certified Artisan Wholesale Broker', issuer: 'International Cheese Federation', status: 'Verified', prim: true }],
      },
      {
        id: IDS.PRO_HENRI, name: 'Henri Moreau', firm: 'Savoie Cave Engineering & Humidity Systems',
        email: 'henri.moreau@morecheese.org', phone: '+33 4 50 55 01 88', license: 'ICF-CAV-2026-005',
        ver: 'Verified', avail: 'OnLeave', years: 21, langs: 'French, English', minR: 250, maxR: 360,
        proBono: false, active: 1, maxC: 4, avgH: 3.8, rating: 4.90, acc: 9, comp: 9,
        bio: 'Master affineur and sandstone cave microclimate engineer consulting on airflow, spruce shelving, and IoT RH telemetry.',
        pas: [{ pa: IDS.PA_COLDCHAIN, lvl: 'Primary', y: 21, prim: true }, { pa: IDS.PA_LAB, lvl: 'Standard', y: 9, prim: false }],
        jurs: [{ jur: IDS.JUR_FR, lic: 'SAV-CAV-1044', yr: 2008, prim: true }, { jur: IDS.JUR_CH, lic: 'CH-AFF-2088', yr: 2011, prim: false }],
        creds: [{ code: 'ICF-MA-2024', name: 'ICF Master Affineur & Cave Auditor', issuer: 'International Cheese Federation', status: 'Verified', prim: true }],
      },
    ];

    let paLinkSeq = 1;
    let jurLinkSeq = 1;
    let credSeq = 1;
    for (const p of pros) {
      const u = userByEmail.get(p.email.toLowerCase());
      await upsert('MJ_BizApps_Referrals: Professional Profiles', p.id, {
        PersonID: personByEmail.get(p.email.toLowerCase()) ?? null,
        OrganizationID: orgByName.values().next().value ?? null,
        UserID: u?.ID ?? null,
        DisplayName: p.name,
        FirmName: p.firm,
        Email: p.email,
        Phone: p.phone,
        LicenseNumber: p.license,
        VerificationStatus: p.ver,
        AvailabilityStatus: p.avail,
        Bio: p.bio,
        YearsExperience: p.years,
        Languages: p.langs,
        HourlyRateMin: p.minR,
        HourlyRateMax: p.maxR,
        AcceptsProBono: p.proBono,
        AcceptsContingency: false,
        ActiveReferralCount: p.active,
        MaxConcurrentReferrals: p.maxC,
        AverageResponseHours: p.avgH,
        AverageRating: p.rating,
        TotalAcceptedCount: p.acc,
        TotalCompletedCount: p.comp,
        ReadinessScore: p.avail === 'Available' ? 94 : p.avail === 'Limited' ? 78 : 42,
        IsActive: true,
      });

      for (const link of p.pas) {
        await upsert('MJ_BizApps_Referrals: Professional Practice Areas', makeUuid('60AA0004', paLinkSeq++), {
          ProfessionalProfileID: p.id, PracticeAreaID: link.pa, ProficiencyLevel: link.lvl, YearsInPractice: link.y, IsPrimary: link.prim,
        });
      }
      for (const link of p.jurs) {
        await upsert('MJ_BizApps_Referrals: Professional Jurisdictions', makeUuid('60AA0005', jurLinkSeq++), {
          ProfessionalProfileID: p.id, JurisdictionID: link.jur, LicenseNumber: link.lic, AdmissionYear: link.yr, StandingStatus: 'GoodStanding', IsPrimary: link.prim,
        });
      }
      for (const c of p.creds) {
        await upsert('MJ_BizApps_Referrals: Professional Credentials', makeUuid('60AA0006', credSeq++), {
          ProfessionalProfileID: p.id,
          JurisdictionID: p.jurs[0].jur,
          CredentialCode: c.code,
          CredentialName: c.name,
          IssuerName: c.issuer,
          ProviderKey: 'ICF_Registry',
          VerificationStatus: c.status,
          IssuedAt: daysAgo(365),
          ExpiresAt: daysFromNow(365),
          VerifiedAt: c.status === 'Verified' ? daysAgo(350) : null,
          IsPrimary: c.prim,
        });
      }
    }
    console.log('  ✔ Seeded 5 ICF Practice Areas, 5 Jurisdictions, 6 Verified Specialists & Credentials');

    // 4. Seed 6 ICF Referral Requests across the entire cascade lifecycle
    await upsert('MJ_BizApps_Referrals: Referral Requests', IDS.REQ_1, {
      RequestNumber: 'ICF-REF-2026-001',
      SeekerName: 'Lucia Ferretti',
      SeekerEmail: 'lucia.ferretti@valdisere-dairy.example',
      SeekerPhone: '+33 4 79 55 01 11',
      SeekerCompany: "Val d'Isère Alpine Creamery",
      PracticeAreaID: IDS.PA_EXPORT,
      JurisdictionID: IDS.JUR_FR,
      ReferralTierID: priorityTierId,
      MatterTitle: 'Urgent US Customs Hold on 24-Month Aged Comté Raw-Milk Lot',
      MatterSummary: 'Port of Newark customs requested supplemental 60-day raw-milk aging verification and veterinary export attestation for a 1.8-ton Alpine Comté holiday allocation.',
      UrgencyLevel: 'Urgent',
      BudgetRange: '$5,000 - $10,000',
      PreferredLanguage: 'English',
      RequiresProBono: false,
      Status: 'Routed',
      CurrentCascadeStep: 1,
      SubmittedAt: daysAgo(0, -3),
    });

    await upsert('MJ_BizApps_Referrals: Referral Requests', IDS.REQ_2, {
      RequestNumber: 'ICF-REF-2026-002',
      SeekerName: 'Diego Castellanos',
      SeekerEmail: 'diego.castellanos@lamancha-real.example',
      SeekerPhone: '+34 926 555 019',
      SeekerCompany: 'Quesería La Mancha Real',
      PracticeAreaID: IDS.PA_COLDCHAIN,
      JurisdictionID: IDS.JUR_FR,
      ReferralTierID: priorityTierId,
      MatterTitle: 'Cold-Chain Excursion Audit — Madrid to Chicago Air Freight Route',
      MatterSummary: 'Two consecutive Manchego Reserva pallets logged 8.4C spikes at transit hub; creamery needs independent cold-chain forensic audit and carrier remediation.',
      UrgencyLevel: 'High',
      BudgetRange: '$3,500 - $7,500',
      PreferredLanguage: 'Spanish',
      RequiresProBono: false,
      Status: 'Accepted',
      AssignedProfessionalID: IDS.PRO_BIANCA,
      CurrentCascadeStep: 2,
      SubmittedAt: daysAgo(2),
      AcceptedAt: daysAgo(1, -18),
    });

    await upsert('MJ_BizApps_Referrals: Referral Requests', IDS.REQ_3, {
      RequestNumber: 'ICF-REF-2026-003',
      SeekerName: 'Gianluca Rossi',
      SeekerEmail: 'gianluca.rossi@parmigiano-heritage.example',
      SeekerPhone: '+39 0521 555 082',
      SeekerCompany: 'Parmigiano Heritage Collective',
      PracticeAreaID: IDS.PA_PDO,
      JurisdictionID: IDS.JUR_IT,
      ReferralTierID: standardTierId,
      MatterTitle: 'PDO Geographical Indication Enforcement Against Mislabelled Grated Blends',
      MatterSummary: 'Consortium member requires EUIPO/US trademark opposition filing against counterfeit alpine grated cheese packaging using protected DOP seals.',
      UrgencyLevel: 'Standard',
      BudgetRange: '$10,000 - $20,000',
      PreferredLanguage: 'Italian',
      RequiresProBono: false,
      Status: 'InProgress',
      AssignedProfessionalID: IDS.PRO_MARCO,
      CurrentCascadeStep: 1,
      SubmittedAt: daysAgo(6),
      AcceptedAt: daysAgo(5, -20),
    });

    await upsert('MJ_BizApps_Referrals: Referral Requests', IDS.REQ_4, {
      RequestNumber: 'ICF-REF-2026-004',
      SeekerName: 'Eleanor Whitfield',
      SeekerEmail: 'eleanor.whitfield@somerset-cheddar.example',
      SeekerPhone: '+44 1749 555 014',
      SeekerCompany: 'Somerset Cheddar Guild',
      PracticeAreaID: IDS.PA_LAB,
      JurisdictionID: IDS.JUR_WI,
      ReferralTierID: standardTierId,
      MatterTitle: 'Heirloom Starter-Culture Bacteriophage Diagnostics & Rotation Protocol',
      MatterSummary: 'Two clothbound cheddar vats showed slowed acidification; seeking ISO-17025 lab phage assay and 4-strain rotation recovery plan.',
      UrgencyLevel: 'Standard',
      BudgetRange: '$4,000 - $6,000',
      PreferredLanguage: 'English',
      RequiresProBono: false,
      Status: 'Completed',
      AssignedProfessionalID: IDS.PRO_HARUTO,
      CurrentCascadeStep: 1,
      SubmittedAt: daysAgo(18),
      AcceptedAt: daysAgo(17),
      CompletedAt: daysAgo(8),
    });

    await upsert('MJ_BizApps_Referrals: Referral Requests', IDS.REQ_5, {
      RequestNumber: 'ICF-REF-2026-005',
      SeekerName: 'Soren Bakke',
      SeekerEmail: 'soren.bakke@nordic-cloudberry.example',
      SeekerPhone: '+47 22 555 012',
      SeekerCompany: 'Nordic Cloudberry Creamery',
      PracticeAreaID: IDS.PA_DISTRIB,
      JurisdictionID: IDS.JUR_CH,
      ReferralTierID: priorityTierId,
      MatterTitle: 'DACH & Benelux Specialty Cheese Monger Allocation Placement',
      MatterSummary: 'Seeking vetted temperature-controlled distributors in Zurich, Munich, and Amsterdam for winter spruce-bark washed-rind wheels.',
      UrgencyLevel: 'High',
      BudgetRange: '$6,000 - $9,000',
      PreferredLanguage: 'English',
      RequiresProBono: false,
      Status: 'Completed',
      AssignedProfessionalID: IDS.PRO_ASTRID,
      CurrentCascadeStep: 1,
      SubmittedAt: daysAgo(22),
      AcceptedAt: daysAgo(21),
      CompletedAt: daysAgo(10),
    });

    await upsert('MJ_BizApps_Referrals: Referral Requests', IDS.REQ_6, {
      RequestNumber: 'ICF-REF-2026-006',
      SeekerName: 'Beatrice Keller',
      SeekerEmail: 'beatrice.keller@appenzell-cellars.example',
      SeekerPhone: '+41 71 555 013',
      SeekerCompany: 'Appenzell Cellar Works',
      PracticeAreaID: IDS.PA_EXPORT,
      JurisdictionID: IDS.JUR_CH,
      ReferralTierID: priorityTierId,
      MatterTitle: 'Cross-Border Raw-Milk Labeling & AOP Dual-Certification Review',
      MatterSummary: 'Pre-shipment audit of trilingual Swiss/EU/US allergen & raw-milk aging labels ahead of Geneva World Cheese Congress distributor launch.',
      UrgencyLevel: 'High',
      BudgetRange: '$4,500 - $8,000',
      PreferredLanguage: 'French',
      RequiresProBono: false,
      Status: 'Routed',
      CurrentCascadeStep: 2,
      SubmittedAt: daysAgo(1, -6),
    });

    // 5. Conflict Check Parties
    await upsert('MJ_BizApps_Referrals: Conflict Check Parties', makeUuid('60AA0009', 1), {
      ReferralRequestID: IDS.REQ_1, PartyName: 'Alpine Bulk Importers LLC', PartyRole: 'Adverse',
      OrganizationName: 'Alpine Bulk Importers LLC', NormalizedName: 'alpine bulk importers llc',
      Notes: 'Competing customs broker contesting port release bond.',
    });
    await upsert('MJ_BizApps_Referrals: Conflict Check Parties', makeUuid('60AA0009', 2), {
      ReferralRequestID: IDS.REQ_6, PartyName: 'Laiterie Jura Holding SA', PartyRole: 'Adverse',
      OrganizationName: 'Laiterie Jura Holding SA', NormalizedName: 'laiterie jura holding sa',
      Notes: 'Existing GI client of Marco Bellini — triggered automatic conflict cascade to Claire Dubois.',
    });

    // 6. Referral Assignments (Cascade Steps with rich ScoreBreakdownJSON)
    const breakdown = (pa, jur, cap, sla, tier) => JSON.stringify({
      practiceAreaScore: pa, jurisdictionScore: jur, capacityScore: cap, slaResponsivenessScore: sla, tierBonus: tier,
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_1A, {
      ReferralRequestID: IDS.REQ_1, ProfessionalProfileID: IDS.PRO_CLAIRE, CascadeOrder: 1,
      MatchScore: 96.4, ScoreBreakdownJSON: breakdown(35, 25, 18.4, 13, 5),
      ConflictStatus: 'Cleared', Status: 'Offered', OfferedAt: daysAgo(0, -3), SLADeadlineAt: hoursFromNow(4),
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_2A, {
      ReferralRequestID: IDS.REQ_2, ProfessionalProfileID: IDS.PRO_HENRI, CascadeOrder: 1,
      MatchScore: 94.2, ScoreBreakdownJSON: breakdown(35, 25, 16.2, 13, 5),
      ConflictStatus: 'Cleared', Status: 'Declined', OfferedAt: daysAgo(2), SLADeadlineAt: daysAgo(1, -16),
      RespondedAt: daysAgo(1, -21), DeclineReason: 'On seasonal alpine cave inspection leave',
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_2B, {
      ReferralRequestID: IDS.REQ_2, ProfessionalProfileID: IDS.PRO_BIANCA, CascadeOrder: 2,
      MatchScore: 93.8, ScoreBreakdownJSON: breakdown(35, 25, 15.8, 13, 5),
      ConflictStatus: 'Cleared', Status: 'Accepted', OfferedAt: daysAgo(1, -20), SLADeadlineAt: daysAgo(1, -12),
      RespondedAt: daysAgo(1, -18), ResponseNotes: 'Accepted — reviewing Madrid-Chicago data loggers today.',
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_3A, {
      ReferralRequestID: IDS.REQ_3, ProfessionalProfileID: IDS.PRO_MARCO, CascadeOrder: 1,
      MatchScore: 95.1, ScoreBreakdownJSON: breakdown(35, 25, 17.1, 13, 5),
      ConflictStatus: 'Cleared', Status: 'Accepted', OfferedAt: daysAgo(6), SLADeadlineAt: daysAgo(5),
      RespondedAt: daysAgo(5, -20), ResponseNotes: 'EUIPO opposition draft underway.',
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_4A, {
      ReferralRequestID: IDS.REQ_4, ProfessionalProfileID: IDS.PRO_HARUTO, CascadeOrder: 1,
      MatchScore: 91.5, ScoreBreakdownJSON: breakdown(35, 25, 14.5, 12, 5),
      ConflictStatus: 'Cleared', Status: 'Accepted', OfferedAt: daysAgo(18), SLADeadlineAt: daysAgo(17),
      RespondedAt: daysAgo(17, -19), ResponseNotes: 'Assay complete; 4-strain rotation restored normal acidification.',
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_5A, {
      ReferralRequestID: IDS.REQ_5, ProfessionalProfileID: IDS.PRO_ASTRID, CascadeOrder: 1,
      MatchScore: 92.2, ScoreBreakdownJSON: breakdown(35, 25, 16.2, 11, 5),
      ConflictStatus: 'Cleared', Status: 'Accepted', OfferedAt: daysAgo(22), SLADeadlineAt: daysAgo(21),
      RespondedAt: daysAgo(21, -20), ResponseNotes: 'Secured Zurich & Munich specialty monger allocations.',
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_6A, {
      ReferralRequestID: IDS.REQ_6, ProfessionalProfileID: IDS.PRO_MARCO, CascadeOrder: 1,
      MatchScore: 94.8, ScoreBreakdownJSON: breakdown(35, 25, 16.8, 13, 5),
      ConflictStatus: 'ConflictFound', ConflictReason: 'Adverse party Laiterie Jura Holding SA is an active GI consortium client.',
      Status: 'ConflictRejected', OfferedAt: daysAgo(1, -6), SLADeadlineAt: daysAgo(1, 2), RespondedAt: daysAgo(1, -4),
    });
    await upsert('MJ_BizApps_Referrals: Referral Assignments', IDS.ASN_6B, {
      ReferralRequestID: IDS.REQ_6, ProfessionalProfileID: IDS.PRO_CLAIRE, CascadeOrder: 2,
      MatchScore: 94.0, ScoreBreakdownJSON: breakdown(35, 25, 16.0, 13, 5),
      ConflictStatus: 'Cleared', Status: 'Offered', OfferedAt: daysAgo(1, -4), SLADeadlineAt: hoursFromNow(6),
    });

    // 7. SLA Escalations (Open, Acknowledged, Resolved)
    await upsert('MJ_BizApps_Referrals: Referral Escalations', makeUuid('60AA000A', 1), {
      ReferralRequestID: IDS.REQ_1, ReferralAssignmentID: IDS.ASN_1A, EscalationLevel: 1,
      TriggerType: 'SLAWarning', Status: 'Open', DedupKey: 'icf-esc-req1-sla-warn-l1',
      RecommendedAction: 'ExtendSLA', NotifierKey: 'icf-ops-concierge',
      Notes: 'Urgent Priority Concierge customs hold passed 60% of 8h SLA window; awaiting specialist acceptance.',
      RaisedAt: daysAgo(0, -1),
      AIRationaleJSON: JSON.stringify({ confidence: 0.91, summary: 'Claire Dubois averages 2.4h response time and holds active INAO/FOAG credentials; recommend 2h SLA grace before cascading to Bianca Fonseca.' }),
    });
    await upsert('MJ_BizApps_Referrals: Referral Escalations', makeUuid('60AA000A', 2), {
      ReferralRequestID: IDS.REQ_6, ReferralAssignmentID: IDS.ASN_6B, EscalationLevel: 2,
      TriggerType: 'SLABreach', Status: 'Acknowledged', DedupKey: 'icf-esc-req6-conflict-cascade-l2',
      RecommendedAction: 'ReassignNextCandidate', NotifierKey: 'icf-ops-concierge',
      Notes: 'Cascade #1 conflict-rejected by Marco Bellini (Laiterie Jura Holding); auto-cascaded to Claire Dubois and acknowledged by ICF Ops.',
      RaisedAt: daysAgo(1, -4), AcknowledgedAt: daysAgo(1, -3),
      AcknowledgedByPersonID: personByEmail.get('bianca.fonseca@morecheese.org') ?? null,
      AIRationaleJSON: JSON.stringify({ confidence: 0.95, summary: 'Conflict cascade executed cleanly in 2h; Claire Dubois cleared all adverse parties with 94.0 match score.' }),
    });
    await upsert('MJ_BizApps_Referrals: Referral Escalations', makeUuid('60AA000A', 3), {
      ReferralRequestID: IDS.REQ_2, ReferralAssignmentID: IDS.ASN_2A, EscalationLevel: 1,
      TriggerType: 'Manual', Status: 'Resolved', DedupKey: 'icf-esc-req2-onleave-l1',
      RecommendedAction: 'ReassignNextCandidate', NotifierKey: 'icf-ops-concierge',
      Notes: 'Candidate #1 Henri Moreau on seasonal cave leave; Bianca Fonseca accepted cascade #2 within 2 hours.',
      RaisedAt: daysAgo(1, -21), AcknowledgedAt: daysAgo(1, -20), ResolvedAt: daysAgo(1, -18),
      ResolvedByPersonID: personByEmail.get('claire.dubois@morecheese.org') ?? null,
      ResolutionNotes: 'Resolved automatically upon Bianca Fonseca acceptance.',
    });

    // 8. Outcomes & Seeker Feedback
    await upsert('MJ_BizApps_Referrals: Referral Outcomes', makeUuid('60AA000B', 1), {
      ReferralRequestID: IDS.REQ_4, ReferralAssignmentID: IDS.ASN_4A, ProfessionalProfileID: IDS.PRO_HARUTO,
      OutcomeStatus: 'Resolved', EngagedAt: daysAgo(17), ClosedAt: daysAgo(8),
      EstimatedFeeAmount: 4800, ReportedFeeAmount: 4650, CurrencyCode: 'USD', ReportedByType: 'Professional',
      ReportedAt: daysAgo(8), AttributionNotes: 'Delivered phage-resistant starter rotation schedule for Somerset Cheddar Guild.',
    });
    await upsert('MJ_BizApps_Referrals: Referral Outcomes', makeUuid('60AA000B', 2), {
      ReferralRequestID: IDS.REQ_5, ReferralAssignmentID: IDS.ASN_5A, ProfessionalProfileID: IDS.PRO_ASTRID,
      OutcomeStatus: 'Resolved', EngagedAt: daysAgo(21), ClosedAt: daysAgo(10),
      EstimatedFeeAmount: 7500, ReportedFeeAmount: 7200, CurrencyCode: 'USD', ReportedByType: 'Operator',
      ReportedAt: daysAgo(10), AttributionNotes: 'Placed winter spruce-bark allocation across 4 DACH specialty mongers.',
    });
    await upsert('MJ_BizApps_Referrals: Referral Feedbacks', makeUuid('60AA000C', 1), {
      ReferralRequestID: IDS.REQ_4, ReferralAssignmentID: IDS.ASN_4A, ProfessionalProfileID: IDS.PRO_HARUTO,
      SubmittedByType: 'Seeker', Rating: 5, OutcomeStatus: 'Resolved',
      Comments: 'Haruto isolated the bacteriophage strain in 48 hours and saved our autumn clothbound cheddar batch.',
      SubmittedAt: daysAgo(7),
    });
    await upsert('MJ_BizApps_Referrals: Referral Feedbacks', makeUuid('60AA000C', 2), {
      ReferralRequestID: IDS.REQ_5, ReferralAssignmentID: IDS.ASN_5A, ProfessionalProfileID: IDS.PRO_ASTRID,
      SubmittedByType: 'Seeker', Rating: 5, OutcomeStatus: 'Resolved',
      Comments: 'Astrid matched us with vetted cold-chain distributors in Zurich and Munich before the holiday window.',
      SubmittedAt: daysAgo(9),
    });

    // 9. Availability Windows
    await upsert('MJ_BizApps_Referrals: Professional Availability Windows', makeUuid('60AA000D', 1), {
      ProfessionalProfileID: IDS.PRO_HENRI, WindowType: 'OnLeave',
      StartsAt: daysAgo(3), EndsAt: daysFromNow(11), CapacityOverride: 0,
      Reason: 'Annual Savoie limestone cave winter humidity calibration tour.', IsActive: true,
    });
    await upsert('MJ_BizApps_Referrals: Professional Availability Windows', makeUuid('60AA000D', 2), {
      ProfessionalProfileID: IDS.PRO_HARUTO, WindowType: 'ReducedCapacity',
      StartsAt: daysAgo(2), EndsAt: daysFromNow(14), CapacityOverride: 2,
      Reason: 'Peak Q4 World Cheese Awards laboratory microbiology validation cycle.', IsActive: true,
    });
    await upsert('MJ_BizApps_Referrals: Professional Availability Windows', makeUuid('60AA000D', 3), {
      ProfessionalProfileID: IDS.PRO_ASTRID, WindowType: 'Paused',
      StartsAt: daysFromNow(18), EndsAt: daysFromNow(28), CapacityOverride: 0,
      Reason: 'Geneva World Cheese Congress distributor showcase.', IsActive: true,
    });

    // 10. Reciprocity Snapshots (Q4 2026)
    const periodStart = new Date('2026-10-01T00:00:00Z');
    const periodEnd = new Date('2026-12-31T00:00:00Z');
    const recipRows = [
      { id: makeUuid('60AA000E', 1), pro: IDS.PRO_CLAIRE, sent: 14, recv: 18, acc: 17, res: 16, br: 0, rate: 0.9444, med: 2.4, idx: 1.285, fee: 38400 },
      { id: makeUuid('60AA000E', 2), pro: IDS.PRO_BIANCA, sent: 11, recv: 15, acc: 14, res: 13, br: 0, rate: 0.9333, med: 3.1, idx: 1.142, fee: 29500 },
      { id: makeUuid('60AA000E', 3), pro: IDS.PRO_MARCO, sent: 12, recv: 14, acc: 12, res: 12, br: 1, rate: 0.8571, med: 4.2, idx: 1.071, fee: 44200 },
      { id: makeUuid('60AA000E', 4), pro: IDS.PRO_HARUTO, sent: 8, recv: 11, acc: 10, res: 10, br: 0, rate: 0.9091, med: 5.5, idx: 0.955, fee: 21800 },
      { id: makeUuid('60AA000E', 5), pro: IDS.PRO_ASTRID, sent: 13, recv: 12, acc: 11, res: 11, br: 0, rate: 0.9167, med: 6.0, idx: 1.310, fee: 26700 },
      { id: makeUuid('60AA000E', 6), pro: IDS.PRO_HENRI, sent: 6, recv: 9, acc: 8, res: 8, br: 1, rate: 0.8889, med: 3.8, idx: 0.840, fee: 18900 },
    ];
    for (const r of recipRows) {
      await upsert('MJ_BizApps_Referrals: Reciprocity Snapshots', r.id, {
        ProfessionalProfileID: r.pro, ComputedAt: daysAgo(0, -1), PeriodStart: periodStart, PeriodEnd: periodEnd,
        ReferralsSent: r.sent, ReferralsReceived: r.recv, ReferralsAccepted: r.acc, ReferralsResolved: r.res,
        SLABreachCount: r.br, AcceptanceRate: r.rate, MedianResponseHours: r.med, ReciprocityIndex: r.idx, AttributedFeeTotal: r.fee,
      });
    }
    console.log('  ✔ Seeded 6 ICF Referral Requests, 8 Cascade Assignments, 2 Conflict Parties, 3 Escalations, 2 Outcomes, 2 Feedbacks, 3 Availability Windows & 6 Reciprocity Snapshots');
    console.log('\n=== More Cheese (ICF) BizApps Referrals Showcase Seed COMPLETE ===\n');
  } finally {
    await new Promise((r) => setTimeout(r, 250));
    await rt.close();
  }
}

main().catch((err) => {
  console.error('[Seed] FATAL:', err);
  process.exit(1);
});
