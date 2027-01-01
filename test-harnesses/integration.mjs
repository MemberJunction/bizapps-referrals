#!/usr/bin/env node
/**
 * Standalone dual-DBMS integration suite runner for BizApps Referrals.
 *
 * Uses `@memberjunction/testing-integration`'s real `BootstrapIntegrationServer`,
 * `IntegrationCheckRegistry` (`GetBundle`, `GetBundleNames`, `GetLifecycle`, `GetAllowedSkip`),
 * and `IsCheckSkip` APIs on both SQL Server (`DB_PLATFORM=sqlserver`) and PostgreSQL
 * (`DB_PLATFORM=postgresql`).
 *
 * Usage:
 *   node test-harnesses/integration.mjs                 # run all bundles (referrals-world)
 *   node test-harnesses/integration.mjs --world-only    # run world seed/verification bundle only
 *   node test-harnesses/integration.mjs --shard=1/1     # sharded execution (1-indexed K/N)
 *   node test-harnesses/integration.mjs --list          # emit JSON execution plan (zero external deps)
 *   node test-harnesses/integration.mjs referrals-world.RW1
 */
import { existsSync, readdirSync, readFileSync } from 'node:fs';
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
  if (filters.length > 0 && shard) {
    return { error: 'Cannot combine explicit bundle/check filters with --shard=K/N.' };
  }
  if (filters.length > 0 && worldOnly) {
    return { error: 'Cannot combine explicit bundle/check filters with --world-only.' };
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

/**
 * Pure check resolver against the real IntegrationCheckRegistry API (`GetBundle`, `GetBundleNames`).
 * Fails closed (returns `{ error }`) if ANY individual filter matches zero checks.
 */
export function ResolveRequests(registry, selected) {
  if (typeof registry?.GetBundle !== 'function' || typeof registry?.GetBundleNames !== 'function') {
    throw new Error('IntegrationCheckRegistry must expose GetBundle and GetBundleNames.');
  }
  const plan = [];
  for (const request of selected) {
    const [bundle, localId] = request.includes('.') ? request.split('.') : [request, null];
    const bundleChecks = registry.GetBundle(bundle);
    const checks = localId ? bundleChecks.filter((c) => c.Id === request) : bundleChecks;
    if (checks.length === 0) {
      return {
        error: `Filter '${request}' matched 0 registered checks. Known bundles: ${registry.GetBundleNames().join(', ')}`,
      };
    }
    plan.push({ request, bundle, checks });
  }
  return { plan };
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

function resolvePackageEntry(pkgDir, pkgJson) {
  const dotExport = typeof pkgJson.exports === 'string'
    ? pkgJson.exports
    : pkgJson.exports?.['.'];
  const relEntry = typeof dotExport === 'string'
    ? dotExport
    : (dotExport?.import ?? dotExport?.default ?? pkgJson.main ?? 'dist/index.js');
  return path.resolve(pkgDir, relEntry);
}

/**
 * Resolves a workspace package (such as private `@mj-biz-apps/referrals-integration-tests`
 * or sibling `@mj-biz-apps/*` packages) directly from `packages/<dir>/package.json` when
 * pnpm's strict `node_modules` tree does not link a leaf package into another package.
 */
export function ResolveWorkspacePackage(name, repoRoot = REPO_ROOT) {
  const workspaceRoots = [
    path.join(repoRoot, 'packages'),
    path.resolve(repoRoot, '..', 'bizapps-common', 'packages'),
    path.resolve(repoRoot, '..', 'bizapps-tasks', 'packages'),
    path.resolve(repoRoot, '..', 'MJ', 'packages'),
  ];
  for (const packagesDir of workspaceRoots) {
    if (!existsSync(packagesDir)) continue;
    let entries;
    try {
      entries = readdirSync(packagesDir, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      if (!entry.isDirectory()) continue;
      const pkgDir = path.join(packagesDir, entry.name);
      const pkgJsonPath = path.join(pkgDir, 'package.json');
      if (!existsSync(pkgJsonPath)) continue;
      try {
        const pkgJson = JSON.parse(readFileSync(pkgJsonPath, 'utf8'));
        if (pkgJson.name === name) {
          return resolvePackageEntry(pkgDir, pkgJson);
        }
      } catch {
        /* ignore malformed package.json */
      }
    }
  }
  return null;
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
  const workspaceEntry = ResolveWorkspacePackage(name);
  if (workspaceEntry && existsSync(workspaceEntry)) {
    return workspaceEntry;
  }
  throw new Error(`Unable to resolve package '${name}'. Build the joined workspace first.`);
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
  const isPostgres = platform === 'postgresql' || platform === 'postgres' || platform === 'pg';
  if (isPostgres) {
    process.env.DB_PLATFORM = 'postgresql';
    process.env.DB_HOST = process.env.PG_HOST ?? process.env.DB_HOST ?? 'localhost';
    process.env.DB_PORT = process.env.PG_PORT ?? process.env.DB_PORT ?? '5432';
    process.env.DB_DATABASE = process.env.PG_DATABASE ?? process.env.DB_DATABASE;
    process.env.DB_USERNAME = process.env.PG_USERNAME ?? process.env.DB_USERNAME ?? 'postgres';
    process.env.DB_PASSWORD = process.env.PG_PASSWORD ?? process.env.DB_PASSWORD ?? '';
  } else {
    process.env.DB_PLATFORM = 'sqlserver';
  }

  const testingMod = await importPkg('@memberjunction/testing-integration');
  const { BootstrapIntegrationServer, IntegrationCheckRegistry, IsCheckSkip } = testingMod;
  if (typeof BootstrapIntegrationServer !== 'function') {
    throw new Error('@memberjunction/testing-integration does not export BootstrapIntegrationServer.');
  }

  // Bootstrap provider, UserCache, StartupManager, and Storage via MJ's canonical server bootstrap.
  const ctx = await BootstrapIntegrationServer();

  // Load Common, Tasks, and Referrals server/entity registrations and check bundles.
  await importPkg('@mj-biz-apps/referrals-entities');
  await importPkg('@mj-biz-apps/referrals-entities-server');
  await importPkg('@mj-biz-apps/referrals-server').then((m) =>
    m.LoadBizAppsReferralsServer?.({ disableAutoSweep: true, disableAutoReciprocity: true }),
  );
  await importPkg('@mj-biz-apps/referrals-actions');
  await importPkg('@mj-biz-apps/referrals-integration-tests');

  const registry = IntegrationCheckRegistry.Instance;
  const resolved = ResolveRequests(registry, parsed.selected);
  if (resolved.error) {
    console.error(`[referrals-integration] ${resolved.error}`);
    await (ctx.ClosePool ? ctx.ClosePool() : ctx.Provider?.Dispose?.());
    process.exit(2);
  }

  let passed = 0;
  let skipped = 0;
  let failed = 0;

  try {
    for (const { bundle, checks } of resolved.plan) {
      const lifecycle = registry.GetLifecycle(bundle);
      console.log(`\n=== ${bundle} (${platform}, ${checks.length} check(s)) ===`);
      if (lifecycle?.Setup) {
        await lifecycle.Setup(ctx);
      }
      try {
        for (const check of checks) {
          const t0 = Date.now();
          try {
            await check.Fn(ctx);
            passed += 1;
            console.log(`  PASS [${check.Id}] ${check.Name} (${Date.now() - t0}ms)`);
          } catch (err) {
            if (typeof IsCheckSkip === 'function' && IsCheckSkip(err)) {
              const allowed = registry.GetAllowedSkip(check.Id);
              if (allowed) {
                skipped += 1;
                console.log(`  SKIP [${check.Id}] ${check.Name} — ${err.message} (allowed: ${allowed})`);
              } else {
                failed += 1;
                console.error(`  FAIL [${check.Id}] ${check.Name} — unallowed skip: ${err.message}`);
              }
            } else {
              failed += 1;
              console.error(`  FAIL [${check.Id}] ${check.Name} (${Date.now() - t0}ms): ${err?.message ?? err}`);
            }
          }
        }
      } finally {
        if (lifecycle?.Teardown) {
          await lifecycle.Teardown(ctx);
        }
      }
    }

    if (passed + failed === 0) {
      throw new Error(`Non-vacuity failure: 0 checks ran (skipped=${skipped}).`);
    }
    console.log(`\nSummary (${platform}): ${passed} passed, ${skipped} skipped, ${failed} failed\n`);
    process.exitCode = failed === 0 ? 0 : 1;
  } finally {
    await (ctx.ClosePool ? ctx.ClosePool() : ctx.Provider?.Dispose?.());
  }
}

const isEntrypoint = process.argv[1] && path.resolve(process.argv[1]) === __filename;
if (isEntrypoint) {
  main().catch((err) => {
    console.error('[referrals-integration] FATAL:', err);
    process.exit(1);
  });
}
