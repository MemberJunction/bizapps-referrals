#!/usr/bin/env node
/**
 * Live End-to-End Integration Test Suite for MemberJunction BizApps Referrals.
 *
 * Pillar 1 (L1-L3): Full ReferralRequest -> ConflictCheckParty -> ReferralAssignment CRUD & teardown
 * Pillar 2 (R1-R3): Multi-persona HTTP GraphQL wire permissions (Owner, UI Analyst, External Unprivileged)
 * Pillar 3 (AI1):   Live-LLM Chief of Staff `Referrals` skill briefing with grounded ICF facts & 0 mutations
 */
import { readFileSync, existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';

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
  throw new Error(`Unable to resolve package '${name}'.`);
}
const importPkg = (name) => import(pathToFileURL(resolvePkg(name)).href);

const args = process.argv.slice(2);
const skipLlm = args.includes('--skip-llm');
const summaryDir = args.includes('--summary-dir') ? args[args.indexOf('--summary-dir') + 1] : null;

const MJAPI_URL = process.env.MJAPI_URL ?? `http://localhost:${process.env.GRAPHQL_PORT ?? 4139}`;
const PRESENTER_EMAIL = (process.env.MJ_DEV_AUTH_DEFAULT_EMAIL ?? 'claire.dubois@morecheese.org').toLowerCase();
const ANALYST_EMAIL = 'bianca.fonseca@morecheese.org';
const EXTERNAL_EMAIL = 'catarina.silva@morecheese.org';
const CHIEF_OF_STAFF_AGENT_ID = 'C05A8E01-4C11-4E8A-9B01-1A2B3C4D5E00';

async function mintDevJwt(email) {
  const res = await fetch(`${MJAPI_URL}/auth/dev-login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email }),
  });
  const text = await res.text();
  const data = JSON.parse(text);
  const token = data?.token ?? data?.Token;
  if (!res.ok || !token) throw new Error(`Dev auth failed for ${email}: HTTP ${res.status} ${text.slice(0, 150)}`);
  return token;
}

async function graphql(token, query, variables = {}) {
  const res = await fetch(`${MJAPI_URL}/`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ query, variables }),
  });
  const body = await res.json();
  if (body.errors?.length) {
    throw new Error(`GraphQL error: ${body.errors.map((e) => e.message).join('; ')}`);
  }
  return body.data;
}

async function gqlRunView(token, entityName, extraFilter = '', fields = [], allowError = false) {
  const q = `
    query RunDynamicView($input: RunDynamicViewInput!) {
      RunDynamicView(input: $input) {
        Success
        ErrorMessage
        RowCount
        Results { Data }
      }
    }
  `;
  const input = { EntityName: entityName };
  if (extraFilter) input.ExtraFilter = extraFilter;
  if (fields.length) input.Fields = fields;
  const data = await graphql(token, q, { input });
  const rv = data?.RunDynamicView;
  if (!rv || !rv.Success) {
    if (allowError) return { denied: true, rows: [] };
    throw new Error(`RunDynamicView(${entityName}) failed: ${rv?.ErrorMessage ?? 'no response'}`);
  }
  const rows = (rv.Results ?? []).map((r) => JSON.parse(r.Data));
  return allowError ? { denied: false, rows } : rows;
}

async function connectProvider() {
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
  const { setupSQLServerClient, SQLServerProviderConfigData, UserCache } = await importPkg('@memberjunction/sqlserver-dataprovider');
  const provider = await setupSQLServerClient(new SQLServerProviderConfigData(pool, process.env.MJ_CORE_SCHEMA ?? '__mj'));
  await UserCache.Instance.Refresh(provider);
  return { provider, pool, users: UserCache.Users, close: () => pool.close() };
}

const results = [];
async function runCheck(id, name, fn) {
  const started = Date.now();
  try {
    const detail = await fn();
    const ms = Date.now() - started;
    results.push({ id, name, passed: true, durationMs: ms, detail: detail ?? null });
    console.log(`  ✔ [${id}] ${name} (${ms}ms)${detail ? ` — ${detail}` : ''}`);
  } catch (err) {
    const ms = Date.now() - started;
    const msg = err instanceof Error ? err.message : String(err);
    results.push({ id, name, passed: false, durationMs: ms, error: msg });
    console.error(`  ✖ [${id}] ${name} (${ms}ms)\n      ${msg}`);
  }
}

async function main() {
  console.log(`\n=== BizApps Referrals Live End-to-End Integration Suite (${MJAPI_URL}) ===\n`);
  const runtime = await connectProvider();

  try {
    const { CompositeKey } = await importPkg('@memberjunction/core');
    const provider = runtime.provider;
    const systemUser =
      runtime.users.find((u) => u?.Name?.trim().toLowerCase() === 'system') ??
      runtime.users.find((u) => u?.Type?.trim().toLowerCase() === 'owner');
    assert(systemUser, 'System/Owner user must exist');

    const [presenterToken, analystToken, externalToken] = await Promise.all([
      mintDevJwt(PRESENTER_EMAIL),
      mintDevJwt(ANALYST_EMAIL),
      mintDevJwt(EXTERNAL_EMAIL),
    ]);
    const loadById = async (entity, id) => entity.InnerLoad(new CompositeKey([{ FieldName: 'ID', Value: id }]));

    // =========================================================================
    // PILLAR 1: Full ReferralRequest -> ConflictCheckParty -> Assignment CRUD
    // =========================================================================
    console.log('--- Pillar 1: Full Referral Lifecycle CRUD + GraphQL Readback ---');
    const suffix = Date.now().toString(36).toUpperCase();
    const created = { reqId: null, conflictId: null, asnId: null };

    const [pas, jurs, tiers, pros] = await Promise.all([
      gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Practice Areas', "Code = 'ICF_RAW_MILK_EXPORT'", ['ID']),
      gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Jurisdictions', "Code = 'EU-FR'", ['ID']),
      gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Tiers', "Code = 'PRIORITY'", ['ID']),
      gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Professional Profiles', "Email = 'claire.dubois@morecheese.org'", ['ID']),
    ]);
    assert(pas[0]?.ID && jurs[0]?.ID && tiers[0]?.ID && pros[0]?.ID, 'Showcase seed taxonomy & Claire Dubois profile must exist');

    try {
      await runCheck('L1', 'Create temporary ICF ReferralRequest & ConflictCheckParty + GraphQL readback', async () => {
        const r = await provider.GetEntityObject('MJ_BizApps_Referrals: Referral Requests', systemUser);
        r.NewRecord();
        r.Set('RequestNumber', `ICF-LIVE-${suffix}`);
        r.Set('SeekerName', 'Amélie Laurent');
        r.Set('SeekerEmail', `amelie.laurent.${suffix.toLowerCase()}@morecheese.org`);
        r.Set('SeekerCompany', 'Fromagerie Mont Blanc');
        r.Set('PracticeAreaID', pas[0].ID);
        r.Set('JurisdictionID', jurs[0].ID);
        r.Set('ReferralTierID', tiers[0].ID);
        r.Set('MatterTitle', `Live Integration Test Export Audit ${suffix}`);
        r.Set('MatterSummary', 'Temporary live integration test verifying raw-milk customs referral routing.');
        r.Set('UrgencyLevel', 'High');
        r.Set('Status', 'Submitted');
        r.Set('SubmittedAt', new Date());
        assert(await r.Save(), `ReferralRequest save failed: ${r.LatestResult?.CompleteMessage}`);
        created.reqId = r.Get('ID');

        const cp = await provider.GetEntityObject('MJ_BizApps_Referrals: Conflict Check Parties', systemUser);
        cp.NewRecord();
        cp.Set('ReferralRequestID', created.reqId);
        cp.Set('PartyName', 'Test Rival Importer SA');
        cp.Set('PartyRole', 'Adverse');
        cp.Set('NormalizedName', 'test rival importer sa');
        assert(await cp.Save(), `ConflictCheckParty save failed: ${cp.LatestResult?.CompleteMessage}`);
        created.conflictId = cp.Get('ID');

        const rows = await gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Requests', `ID = '${created.reqId}'`, ['ID', 'RequestNumber', 'Status']);
        assert(rows.length === 1 && rows[0].RequestNumber === `ICF-LIVE-${suffix}`, 'GraphQL readback failed');
        return `req=${rows[0].RequestNumber}, conflict party linked`;
      });

      await runCheck('L2', 'Route cascade ReferralAssignment with MatchScore & ScoreBreakdownJSON + verify GraphQL readback', async () => {
        const a = await provider.GetEntityObject('MJ_BizApps_Referrals: Referral Assignments', systemUser);
        a.NewRecord();
        a.Set('ReferralRequestID', created.reqId);
        a.Set('ProfessionalProfileID', pros[0].ID);
        a.Set('CascadeOrder', 1);
        a.Set('MatchScore', 95.5);
        a.Set('ScoreBreakdownJSON', JSON.stringify({ practiceAreaScore: 35, jurisdictionScore: 25, capacityScore: 17.5, slaResponsivenessScore: 13, tierBonus: 5 }));
        a.Set('ConflictStatus', 'Cleared');
        a.Set('Status', 'Offered');
        a.Set('OfferedAt', new Date());
        a.Set('SLADeadlineAt', new Date(Date.now() + 8 * 3600_000));
        assert(await a.Save(), `ReferralAssignment save failed: ${a.LatestResult?.CompleteMessage}`);
        created.asnId = a.Get('ID');

        const rows = await gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Assignments', `ID = '${created.asnId}'`, ['ID', 'MatchScore', 'Status']);
        assert(rows.length === 1 && Number(rows[0].MatchScore) === 95.5, 'Assignment GraphQL readback mismatch');
        return `assignment=${created.asnId.slice(0, 8)}, matchScore=95.5`;
      });

      await runCheck('L3', 'Clean teardown of temporary Referral records', async () => {
        for (const [ent, id] of [
          ['MJ_BizApps_Referrals: Referral Assignments', created.asnId],
          ['MJ_BizApps_Referrals: Conflict Check Parties', created.conflictId],
          ['MJ_BizApps_Referrals: Referral Requests', created.reqId],
        ]) {
          if (!id) continue;
          const e = await provider.GetEntityObject(ent, systemUser);
          await loadById(e, id);
          assert(await e.Delete(), `Delete failed for ${ent}`);
        }
        return 'All temporary Referral test records deleted cleanly';
      });
    } finally {
      for (const [ent, id] of [
        ['MJ_BizApps_Referrals: Referral Assignments', created.asnId],
        ['MJ_BizApps_Referrals: Conflict Check Parties', created.conflictId],
        ['MJ_BizApps_Referrals: Referral Requests', created.reqId],
      ]) {
        if (!id) continue;
        try { const e = await provider.GetEntityObject(ent, systemUser); if (await loadById(e, id)) await e.Delete(); } catch { /* ignore */ }
      }
    }

    // =========================================================================
    // PILLAR 2: Multi-Persona GraphQL Wire Permissions (:4139)
    // =========================================================================
    console.log('\n--- Pillar 2: Multi-Persona GraphQL Wire Permissions (:4139) ---');

    await runCheck('R1', 'Owner (Claire Dubois) reads all 6 ICF referrals, 6 specialists, 3 escalations & credentials over GraphQL', async () => {
      const [reqs, profiles, escs, creds] = await Promise.all([
        gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Requests', "RequestNumber LIKE 'ICF-REF-%'", ['ID', 'RequestNumber', 'Status']),
        gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Professional Profiles', "Email LIKE '%@morecheese.org'", ['ID', 'DisplayName']),
        gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Escalations', "DedupKey LIKE 'icf-esc-%'", ['ID', 'Status', 'TriggerType']),
        gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Professional Credentials', '', ['ID', 'CredentialCode', 'VerificationStatus']),
      ]);
      assert(reqs.length >= 6, `Expected >=6 ICF referral requests, got ${reqs.length}`);
      assert(profiles.length >= 6, `Expected >=6 ICF specialists, got ${profiles.length}`);
      assert(escs.length >= 3, `Expected >=3 escalations, got ${escs.length}`);
      assert(creds.length >= 7, `Expected >=7 credentials, got ${creds.length}`);
      return `${reqs.length} requests, ${profiles.length} pros, ${escs.length} escalations, ${creds.length} credentials`;
    });

    await runCheck('R2', 'Internal UI Specialist (Bianca Fonseca) reads ICF referral requests & verified credentials cleanly', async () => {
      const [reqs, creds] = await Promise.all([
        gqlRunView(analystToken, 'MJ_BizApps_Referrals: Referral Requests', "RequestNumber LIKE 'ICF-REF-%'", ['ID', 'RequestNumber']),
        gqlRunView(analystToken, 'MJ_BizApps_Referrals: Professional Credentials', '', ['ID', 'CredentialCode']),
      ]);
      assert(reqs.length >= 6 && creds.length >= 7, `UI specialist read mismatch: reqs=${reqs.length}, creds=${creds.length}`);
      return `Bianca reads ${reqs.length} requests & ${creds.length} credentials over GraphQL`;
    });

    await runCheck('R3', 'External Unprivileged User (Catarina Silva, Form Respondent / Space Participant) is denied Referrals entities', async () => {
      const [reqs, prosRes, escs] = await Promise.all([
        gqlRunView(externalToken, 'MJ_BizApps_Referrals: Referral Requests', '', ['ID', 'RequestNumber'], true),
        gqlRunView(externalToken, 'MJ_BizApps_Referrals: Professional Profiles', '', ['ID', 'DisplayName'], true),
        gqlRunView(externalToken, 'MJ_BizApps_Referrals: Referral Escalations', '', ['ID', 'Status'], true),
      ]);
      assert(reqs.denied || reqs.rows.length === 0, `External user leaked ${reqs.rows.length} Referral Requests!`);
      assert(prosRes.denied || prosRes.rows.length === 0, `External user leaked ${prosRes.rows.length} Professional Profiles!`);
      assert(escs.denied || escs.rows.length === 0, `External user leaked ${escs.rows.length} Escalations!`);
      return `0 leaked requests (${reqs.denied ? 'denied' : '0 rows'}), 0 leaked pros, 0 leaked escalations`;
    });

    // =========================================================================
    // PILLAR 3: Live-LLM Chief of Staff `Referrals` Skill Execution
    // =========================================================================
    console.log('\n--- Pillar 3: Live-LLM Chief of Staff Referrals Skill Execution (:4139) ---');

    if (skipLlm) {
      console.log('  ⊘ [AI1] Skipped (--skip-llm)');
    } else {
      await runCheck('AI1', 'Live-LLM Chief of Staff executes Referrals skill with grounded ICF SLA/cascade briefing & zero mutations', async () => {
        const beforeReqs = await gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Requests', '', ['ID']);
        const promptText =
          'Give me a concise executive briefing in markdown bullets of our International Cheese Federation (ICF) referral pipeline: list our open or routed urgent referrals (with request numbers), highlight any open SLA warning or conflict-rejected cascade, and identify our top-ranked specialist on the Q4 reciprocity scorecard. Read-only briefing — do not modify or route any records.';

        const runMutation = `
          mutation RunCoS($agentId: String!, $messages: String!, $sessionId: String!) {
            RunAIAgent(agentId: $agentId, messages: $messages, sessionId: $sessionId) {
              success
              errorMessage
              result
            }
          }
        `;
        let out = null;
        for (let attempt = 1; attempt <= 2; attempt++) {
          const data = await graphql(presenterToken, runMutation, {
            agentId: CHIEF_OF_STAFF_AGENT_ID,
            messages: JSON.stringify([{ role: 'user', content: promptText }]),
            sessionId: `icf-referrals-live-integ-${Date.now()}-${attempt}`,
          });
          out = data?.RunAIAgent;
          if (out && out.success) break;
        }
        assert(out && out.success, `RunAIAgent(Chief of Staff) failed: ${out?.errorMessage ?? JSON.stringify(out)}`);
        const parsed = typeof out.result === 'string' ? JSON.parse(out.result) : out.result;
        const primaryText = String(parsed?.payload?.message ?? parsed?.message ?? parsed?.agentRun?.Message ?? parsed?.finalStep?.response ?? '');
        const responseText = `${primaryText}\n${JSON.stringify(parsed?.payload ?? '')}`;
        assert(responseText.length > 80, `Expected substantive answer, got ${responseText.length} chars`);

        const hits = {
          requestIds: /ICF-REF-2026-001|ICF-REF-2026-006/i.test(responseText),
          conflictOrSla: /SLAWarning|SLABreach|Conflict|Laiterie Jura|Comté|customs/i.test(responseText),
          specialists: /Claire Dubois|Astrid Lindqvist|Marco Bellini|Bianca Fonseca/i.test(responseText),
          reciprocity: /reciprocity|1\.31|1\.28|1\.285|scorecard/i.test(responseText),
        };
        const hitCount = Object.values(hits).filter(Boolean).length;
        assert(hitCount >= 3, `Expected >=3 grounded ICF Referrals facts (${JSON.stringify(hits)}), got:\n${responseText.slice(0, 600)}`);

        const recentRuns = await gqlRunView(presenterToken, 'MJ: AI Agent Runs', `AgentID = '${CHIEF_OF_STAFF_AGENT_ID}'`, ['ID', 'TotalTokensUsed']);
        const tokens = Number(recentRuns[recentRuns.length - 1]?.TotalTokensUsed ?? 0);
        assert(tokens > 0, `Expected real LLM tokens > 0, got ${tokens}`);

        const afterReqs = await gqlRunView(presenterToken, 'MJ_BizApps_Referrals: Referral Requests', '', ['ID']);
        assert(beforeReqs.length === afterReqs.length, 'Read-only Referrals briefing must produce ZERO mutations');
        return `tokens=${tokens}, grounded=${hitCount}/4 (${Object.keys(hits).filter((k) => hits[k]).join(',')}), 0 mutations`;
      });
    }
  } finally {
    await new Promise((r) => setTimeout(r, 250));
    await runtime.close();
  }

  const passed = results.filter((r) => r.passed).length;
  const failed = results.filter((r) => !r.passed).length;
  console.log(`\n${failed === 0 ? 'PASS' : 'FAIL'} — ${passed} passed, ${failed} failed\n`);
  if (summaryDir) {
    mkdirSync(summaryDir, { recursive: true });
    writeFileSync(join(summaryDir, 'integration-live-summary.json'), JSON.stringify({ mjapiUrl: MJAPI_URL, passed, failed, checks: results }, null, 2));
  }
  process.exit(failed === 0 ? 0 : 1);
}

main().catch((err) => {
  console.error('[LiveIntegration] FATAL:', err);
  process.exit(1);
});
