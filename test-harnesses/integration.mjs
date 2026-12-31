#!/usr/bin/env node
/**
 * Standalone dual-DBMS integration suite runner for BizApps Referrals.
 *
 * Executes registered `@mj-biz-apps/referrals-integration-tests` check bundles against either
 * SQL Server (`DB_PLATFORM=sqlserver`, default) or PostgreSQL (`DB_PLATFORM=postgresql`).
 *
 * Usage:
 *   node test-harnesses/integration.mjs                 # run all bundles (referrals-world)
 *   node test-harnesses/integration.mjs --world-only    # run world seed/verification bundle only
 *   node test-harnesses/integration.mjs --shard=1/1     # sharded execution (1-indexed K/N)
 *   node test-harnesses/integration.mjs --list          # emit JSON execution plan (zero external deps)
 *   node test-harnesses/integration.mjs referrals-world.RW1
 */
import { existsSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, '..');

export const WORLD_BUNDLES = ['referrals-world'];
export const DOMAIN_BUNDLES = [];
export const ALL_BUNDLES = [...WORLD_BUNDLES, ...DOMAIN_BUNDLES];

export function ParseShardSpec(spec) {
  if (typeof spec !== 'string' || !/^\d+\/\d+$/.test(spec.trim())) {
    return { error: `Invalid --shard spec '${String(spec)}'. Expected K/N (1-indexed), e.g. 1/2.` };
  }
  const [idxStr, totalStr] = spec.trim().split('/');
  const index = Number(idxStr);
  const total = Number(totalStr);
  if (!Number.isInteger(index) || !Number.isInteger(total) || total < 1 || index < 1 || index > total) {
    return { error: `Invalid --shard bounds '${spec}': index must satisfy 1 <= index <= total.` };
  }
  return { index, total };
}

export function PartitionBundles(bundles, shard) {
  return bundles.filter((_, i) => (i % shard.total) + 1 === shard.index);
}

export function ParseArgs(argv) {
  const filters = [];
  let worldOnly = false;
  let listOnly = false;
  let shard = null;

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--world-only') {
      worldOnly = true;
    } else if (arg === '--list') {
      listOnly = true;
    } else if (arg === '--shard') {
      return { error: 'Missing value for --shard. Use --shard=K/N (e.g. --shard=1/2).' };
    } else if (arg.startsWith('--shard=')) {
      const parsed = ParseShardSpec(arg.slice('--shard='.length));
      if (parsed.error) return { error: parsed.error };
      shard = parsed;
    } else if (arg.startsWith('--')) {
      return { error: `Unknown flag '${arg}'. Supported flags: --world-only, --shard=K/N, --list.` };
    } else {
      filters.push(arg);
    }
  }

  if (worldOnly && shard) {
    return { error: 'Cannot combine --world-only and --shard=K/N.' };
  }

  let selected;
  if (filters.length > 0) {
    selected = filters;
  } else if (worldOnly) {
    selected = [...WORLD_BUNDLES];
  } else if (shard) {
    const pool = DOMAIN_BUNDLES.length > 0 ? PartitionBundles(DOMAIN_BUNDLES, shard) : [];
    selected = [...WORLD_BUNDLES, ...pool];
  } else {
    selected = [...ALL_BUNDLES];
  }

  return { filters, worldOnly, listOnly, shard, selected };
}

function loadEnvIfNeeded() {
  if (process.env.DB_DATABASE || process.env.PG_DATABASE) return;
  for (const cand of [
    process.env.MJ_ENV_FILE,
    path.join(REPO_ROOT, '.env'),
    path.resolve(REPO_ROOT, '..', '.env'),
    path.resolve(REPO_ROOT, '..', 'MJ', '.env'),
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

function resolvePkg(name) {
  const req = createRequire(import.meta.url);
  for (const base of [
    REPO_ROOT,
    path.join(REPO_ROOT, 'packages', 'IntegrationTests'),
    path.join(REPO_ROOT, 'packages', 'Server'),
    path.resolve(REPO_ROOT, '..'),
    path.resolve(REPO_ROOT, '..', 'MJ'),
    path.resolve(REPO_ROOT, '..', 'MJ', 'packages', 'MJAPI'),
  ]) {
    try {
      return req.resolve(name, { paths: [base] });
    } catch {
      /* try next */
    }
  }
  throw new Error(`Unable to resolve package '${name}'. Run pnpm build in the joined workspace first.`);
}

async function importPkg(name) {
  try {
    return await import(name);
  } catch {
    return await import(pathToFileURL(resolvePkg(name)).href);
  }
}

async function main() {
  const parsed = ParseArgs(process.argv.slice(2));
  if (parsed.error) {
    console.error(`[referrals-integration] ${parsed.error}`);
    process.exit(2);
  }

  if (parsed.listOnly) {
    console.log(
      JSON.stringify(
        {
          worldBundles: WORLD_BUNDLES,
          domainBundles: DOMAIN_BUNDLES,
          allBundles: ALL_BUNDLES,
          selected: parsed.selected,
          shard: parsed.shard,
        },
        null,
        2,
      ),
    );
    return;
  }

  loadEnvIfNeeded();

  const platform = (process.env.DB_PLATFORM || 'sqlserver').toLowerCase();
  const coreSchema = process.env.MJ_CORE_SCHEMA || '__mj';

  // Import entity/server/integration packages so ClassFactory & IntegrationCheckRegistry populate.
  await importPkg('@mj-biz-apps/referrals-entities');
  await importPkg('@mj-biz-apps/referrals-entities-server');
  await importPkg('@mj-biz-apps/referrals-server');
  await importPkg('@mj-biz-apps/referrals-actions');
  await importPkg('@mj-biz-apps/referrals-integration-tests');

  const { IntegrationCheckRegistry, RunIntegrationChecks } = await importPkg('@memberjunction/testing-integration');
  const { Metadata } = await importPkg('@memberjunction/core');

  let provider;
  let closeDb;
  let systemUser;

  if (platform === 'postgresql' || platform === 'postgres' || platform === 'pg') {
    const pgMod = await importPkg('pg');
    const Pool = pgMod.Pool ?? pgMod.default?.Pool;
    const pool = new Pool({
      host: process.env.PG_HOST ?? process.env.DB_HOST ?? 'localhost',
      port: Number(process.env.PG_PORT ?? process.env.DB_PORT ?? 5432),
      database: process.env.PG_DATABASE ?? process.env.DB_DATABASE,
      user: process.env.PG_USERNAME ?? process.env.DB_USERNAME ?? 'postgres',
      password: process.env.PG_PASSWORD ?? process.env.DB_PASSWORD,
      max: 10,
    });
    const { setupPostgreSQLClient, PostgreSQLProviderConfigData, UserCache } = await importPkg(
      '@memberjunction/postgresql-dataprovider',
    );
    provider = await setupPostgreSQLClient(new PostgreSQLProviderConfigData(pool, coreSchema));
    await UserCache.Instance.Refresh(provider);
    systemUser =
      UserCache.Users.find((u) => u?.Name?.trim().toLowerCase() === 'system') ??
      UserCache.Users.find((u) => u?.Type?.trim().toLowerCase() === 'owner');
    closeDb = () => pool.end();
  } else {
    const sqlProviderEntry = resolvePkg('@memberjunction/sqlserver-dataprovider');
    const sql = createRequire(sqlProviderEntry)('mssql');
    const pool = await new sql.ConnectionPool({
      server: process.env.DB_HOST ?? 'localhost',
      port: Number(process.env.DB_PORT ?? 1433),
      database: process.env.DB_DATABASE,
      user: process.env.DB_USERNAME,
      password: process.env.DB_PASSWORD,
      options: {
        encrypt: process.env.DB_ENCRYPT !== 'false',
        trustServerCertificate: process.env.DB_TRUST_SERVER_CERTIFICATE !== 'false',
      },
      pool: { max: 10, min: 1 },
      requestTimeout: 120_000,
    }).connect();
    const { setupSQLServerClient, SQLServerProviderConfigData, UserCache } = await importPkg(
      '@memberjunction/sqlserver-dataprovider',
    );
    provider = await setupSQLServerClient(new SQLServerProviderConfigData(pool, coreSchema));
    await UserCache.Instance.Refresh(provider);
    systemUser =
      UserCache.Users.find((u) => u?.Name?.trim().toLowerCase() === 'system') ??
      UserCache.Users.find((u) => u?.Type?.trim().toLowerCase() === 'owner');
    closeDb = () => pool.close();
  }

  if (!systemUser) {
    await closeDb();
    throw new Error('System/Owner user not found in UserCache.');
  }

  Metadata.Provider = provider;

  try {
    const registered = IntegrationCheckRegistry.Instance.ListChecks
      ? IntegrationCheckRegistry.Instance.ListChecks()
      : [];
    const selectedChecks = registered.filter((c) =>
      parsed.selected.some((f) => c.Id === f || c.Id.startsWith(`${f}.`)),
    );
    if (selectedChecks.length === 0) {
      throw new Error(
        `Non-vacuity failure: 0 checks matched filters [${parsed.selected.join(', ')}] out of ${registered.length} registered checks.`,
      );
    }

    console.log(
      `\n=== BizApps Referrals Integration Suite (${platform}) — running ${selectedChecks.length} check(s) ===\n`,
    );

    let passed = 0;
    let failed = 0;
    if (typeof RunIntegrationChecks === 'function') {
      const summary = await RunIntegrationChecks({
        Provider: provider,
        User: systemUser,
        CheckIds: selectedChecks.map((c) => c.Id),
      });
      passed = summary?.Passed ?? 0;
      failed = summary?.Failed ?? 0;
    } else {
      const ctx = { Provider: provider, User: systemUser };
      for (const chk of selectedChecks) {
        const t0 = Date.now();
        try {
          await chk.Fn(ctx);
          passed += 1;
          console.log(`  PASS [${chk.Id}] ${chk.Name} (${Date.now() - t0}ms)`);
        } catch (err) {
          failed += 1;
          console.error(`  FAIL [${chk.Id}] ${chk.Name} (${Date.now() - t0}ms): ${err?.message ?? err}`);
        }
      }
    }

    if (passed + failed === 0) {
      throw new Error('Non-vacuity failure: 0 checks executed.');
    }
    console.log(`\nSummary (${platform}): ${passed} passed, ${failed} failed\n`);
    process.exitCode = failed === 0 ? 0 : 1;
  } finally {
    await closeDb();
  }
}

const isEntrypoint = process.argv[1] && path.resolve(process.argv[1]) === __filename;
if (isEntrypoint) {
  main().catch((err) => {
    console.error('[referrals-integration] FATAL:', err);
    process.exit(1);
  });
}
