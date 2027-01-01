import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ResolveRequests, ResolveWorkspacePackage } from './integration.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = join(HERE, '..');
const HARNESS = join(HERE, 'integration.mjs');

test('bizapps-referrals integration.mjs: bidirectional parity with packages/IntegrationTests/src/checks', () => {
  const checksDir = join(REPO_ROOT, 'packages', 'IntegrationTests', 'src', 'checks');
  const declared = new Set();
  for (const file of readdirSync(checksDir).filter((f) => f.endsWith('.checks.ts'))) {
    const src = readFileSync(join(checksDir, file), 'utf8');
    const m = src.match(/const\s+BUNDLE\s*=\s*['"]([^'"]+)['"]/);
    if (m) declared.add(m[1]);
  }
  assert.ok(declared.size > 0, 'Expected at least one check bundle in packages/IntegrationTests/src/checks');

  const res = spawnSync(process.execPath, [HARNESS, '--list'], { encoding: 'utf8' });
  assert.equal(res.status, 0, res.stderr);
  const plan = JSON.parse(res.stdout);
  assert.deepEqual([...plan.allBundles].sort(), [...declared].sort(), 'Harness ALL_BUNDLES must match on-disk bundles in both directions');
});

test('bizapps-referrals integration.mjs: ResolveRequests uses real GetBundle/GetBundleNames API and rejects unknown filters', () => {
  const fakeRegistry = {
    GetBundleNames: () => ['referrals-world'],
    GetBundle: (name) =>
      name === 'referrals-world'
        ? [
            { Id: 'referrals-world.RW1', Name: 'RW1', Fn: async () => {} },
            { Id: 'referrals-world.RW2', Name: 'RW2', Fn: async () => {} },
          ]
        : [],
  };

  const whole = ResolveRequests(fakeRegistry, ['referrals-world']);
  assert.equal(whole.error, undefined);
  assert.equal(whole.plan.length, 1);
  assert.equal(whole.plan[0].checks.length, 2);

  const single = ResolveRequests(fakeRegistry, ['referrals-world.RW2']);
  assert.equal(single.error, undefined);
  assert.deepEqual(
    single.plan[0].checks.map((c) => c.Id),
    ['referrals-world.RW2'],
  );

  const withTypo = ResolveRequests(fakeRegistry, ['referrals-world', 'typo-bundle']);
  assert.match(withTypo.error ?? '', /typo-bundle/, 'Any unknown filter must fail closed even when another filter matches');

  const src = readFileSync(HARNESS, 'utf8');
  assert.doesNotMatch(src, /ListChecks|RunIntegrationChecks|setupPostgreSQLClient/, 'Harness must only call real @memberjunction/testing-integration APIs');
  assert.match(src, /BootstrapIntegrationServer/);
  assert.match(src, /GetLifecycle/);
  assert.match(src, /IsCheckSkip/);
});

test('bizapps-referrals integration.mjs: ResolveWorkspacePackage locates private integration-tests package without node_modules symlink', () => {
  const entry = ResolveWorkspacePackage('@mj-biz-apps/referrals-integration-tests', REPO_ROOT);
  assert.equal(entry, join(REPO_ROOT, 'packages', 'IntegrationTests', 'dist', 'index.js'));
  assert.equal(ResolveWorkspacePackage('@mj-biz-apps/does-not-exist', REPO_ROOT), null);
});

test('bizapps-referrals integration.mjs: invalid --shard and conflicting args exit 2 cleanly', () => {
  for (const args of [
    ['--shard'],
    ['--shard=0/1'],
    ['--shard=2/1'],
    ['--world-only', '--shard=1/1'],
    ['--shard=1/1', 'referrals-world'],
    ['--world-only', 'referrals-world'],
  ]) {
    const res = spawnSync(process.execPath, [HARNESS, ...args], { encoding: 'utf8' });
    assert.equal(res.status, 2, `expected exit 2 for ${args.join(' ')}, got ${res.status}`);
    assert.doesNotMatch(res.stderr, /\n\s+at /);
  }
});

test('integration.yml: preserves 4-layer OpenApp DAG order, working-directories, schemas, and migration dirs on SQL + PG', () => {
  const yml = readFileSync(join(REPO_ROOT, '.github', 'workflows', 'integration.yml'), 'utf8');
  const sqlSplit = yml.split('\n  integration-sqlserver:\n');
  assert.equal(sqlSplit.length, 2);
  const pgSplit = sqlSplit[1].split('\n  integration-postgres:\n');
  assert.equal(pgSplit.length, 2);
  const [sqlBlock, pgBlock] = pgSplit;

  for (const [label, block, layers] of [
    [
      'SQL Server',
      sqlBlock,
      [
        { step: 'Apply MJ Core', cmd: 'packages/MJCLI/bin/run.js migrate' },
        { step: 'Apply BizApps Common', dir: '../bizapps-common', cmd: 'migrate --schema __mj_BizAppsCommon --dir ./migrations' },
        { step: 'Apply BizApps Tasks', dir: '../bizapps-tasks', cmd: 'migrate --schema __mj_BizAppsTasks --dir ./migrations' },
        { step: 'Apply BizApps Referrals', cmd: 'migrate --schema __mj_BizAppsReferrals --dir ./migrations' },
      ],
    ],
    [
      'PostgreSQL',
      pgBlock,
      [
        { step: 'Apply MJ Core', cmd: 'packages/MJCLI/bin/run.js migrate' },
        { step: 'Apply BizApps Common', dir: '../bizapps-common', cmd: 'migrate --schema __mj_bizappscommon --dir ./migrations-pg' },
        { step: 'Apply BizApps Tasks', dir: '../bizapps-tasks', cmd: 'migrate --schema __mj_bizappstasks --dir ./migrations-pg' },
        { step: 'Apply BizApps Referrals', cmd: 'migrate --schema __mj_bizappsreferrals --dir ./migrations-pg' },
      ],
    ],
  ]) {
    let prev = -1;
    for (const layer of layers) {
      const idx = block.indexOf(layer.step);
      assert.ok(idx > prev, `${label}: step '${layer.step}' must appear after previous layer`);
      const nextStepIdx = block.indexOf('\n      - name:', idx + 1);
      const section = nextStepIdx === -1 ? block.slice(idx) : block.slice(idx, nextStepIdx);
      assert.ok(section.includes(layer.cmd), `${label}: step '${layer.step}' missing '${layer.cmd}'`);
      if (layer.dir) {
        assert.ok(section.includes(`working-directory: ${layer.dir}`), `${label}: step '${layer.step}' missing working-directory: ${layer.dir}`);
      }
      prev = idx;
    }
    const runIdx = block.indexOf('node test-harnesses/integration.mjs');
    assert.ok(runIdx > prev, `${label}: integration.mjs must run after Layer 3 Referrals`);
    assert.ok(
      block.includes('--filter="@mj-biz-apps/referrals-integration-tests..."'),
      `${label}: must build only the server/integration-test closure (excluding referrals-ng)`,
    );
  }

  assert.ok(
    pgBlock.includes("'MJ_BizApps_Common: Activity Links'"),
    'PostgreSQL Layer 1 must heal omitted bizapps-common virtual EntityField rows before sync push',
  );
  assert.ok(
    pgBlock.includes('spCreateTaskActivity'),
    'PostgreSQL Layer 2 must fix spCreateTaskActivity RETURNS TABLE',
  );
  assert.ok(
    pgBlock.includes("SET \"SchemaName\" = '__mj_bizappsreferrals'"),
    'PostgreSQL Layer 3 must normalize Entity.SchemaName to lowercase __mj_bizappsreferrals',
  );
});

test('build.yml: provides placeholder DB env vars for post-build IntegrationCheckRegistry verification', () => {
  const buildYml = readFileSync(join(REPO_ROOT, '.github', 'workflows', 'build.yml'), 'utf8');
  const stepIdx = buildYml.indexOf('Verify built IntegrationCheckRegistry matches integration.mjs');
  assert.ok(stepIdx > 0, 'Expected post-build IntegrationCheckRegistry verification step in build.yml');
  const nextStepIdx = buildYml.indexOf('\n      - name:', stepIdx + 1);
  const stepBlock = nextStepIdx === -1 ? buildYml.slice(stepIdx) : buildYml.slice(stepIdx, nextStepIdx);
  for (const envVar of ['DB_DATABASE:', 'DB_USERNAME:', 'DB_PASSWORD:']) {
    assert.ok(stepBlock.includes(envVar), `build.yml registry verification step missing ${envVar}`);
  }
});

test('metadata: catalog and action-param records declare explicit primaryKey.ID for idempotent sync push', () => {
  const files = [
    'metadata/practice-areas/.referrals-practice-areas.json',
    'metadata/jurisdictions/.referrals-jurisdictions.json',
    'metadata/referral-tiers/.referrals-tiers.json',
    'metadata/actions/.referrals-actions.json',
  ];
  for (const rel of files) {
    const records = JSON.parse(readFileSync(join(REPO_ROOT, rel), 'utf8'));
    assert.ok(Array.isArray(records) && records.length > 0, `${rel} must contain records`);
    for (const [idx, rec] of records.entries()) {
      assert.ok(rec.primaryKey?.ID, `${rel}[${idx}] missing primaryKey.ID`);
      for (const [relEntity, children] of Object.entries(rec.relatedEntities ?? {})) {
        for (const [cIdx, child] of children.entries()) {
          assert.ok(child.primaryKey?.ID, `${rel}[${idx}].${relEntity}[${cIdx}] missing primaryKey.ID`);
        }
      }
    }
  }
});
