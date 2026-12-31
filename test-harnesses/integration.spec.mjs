import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = join(HERE, '..');
const HARNESS = join(HERE, 'integration.mjs');

test('bizapps-referrals integration.mjs: covers EVERY bundle declared in packages/IntegrationTests/src/checks', () => {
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
  const wired = new Set(plan.allBundles);
  for (const b of declared) {
    assert.ok(wired.has(b), `Bundle '${b}' declared on disk is missing from test-harnesses/integration.mjs`);
  }
});

test('bizapps-referrals integration.mjs: invalid --shard args exit 2 cleanly', () => {
  for (const args of [['--shard'], ['--shard=0/1'], ['--shard=2/1'], ['--world-only', '--shard=1/1']]) {
    const res = spawnSync(process.execPath, [HARNESS, ...args], { encoding: 'utf8' });
    assert.equal(res.status, 2, `expected exit 2 for ${args.join(' ')}, got ${res.status}`);
    assert.doesNotMatch(res.stderr, /\n\s+at /);
  }
});

test('integration.yml: preserves 4-layer OpenApp DAG order on SQL Server and PostgreSQL', () => {
  const yml = readFileSync(join(REPO_ROOT, '.github', 'workflows', 'integration.yml'), 'utf8');
  const sqlBlock = yml.split('\n  integration-sqlserver:\n')[1].split('\n  integration-postgres:\n')[0];
  const pgBlock = yml.split('\n  integration-postgres:\n')[1];

  for (const [label, block] of [
    ['SQL Server', sqlBlock],
    ['PostgreSQL', pgBlock],
  ]) {
    const mjIdx = block.indexOf('Apply MJ Core');
    const commonIdx = block.indexOf('Apply BizApps Common');
    const tasksIdx = block.indexOf('Apply BizApps Tasks');
    const refIdx = block.indexOf('Apply BizApps Referrals');
    const runIdx = block.indexOf('node test-harnesses/integration.mjs');
    assert.ok(
      mjIdx > 0 && commonIdx > mjIdx && tasksIdx > commonIdx && refIdx > tasksIdx && runIdx > refIdx,
      `${label} job must strictly preserve MJ -> common -> tasks -> referrals -> integration.mjs ordering`,
    );
  }
});
