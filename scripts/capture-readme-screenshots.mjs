#!/usr/bin/env node
/**
 * Automated HiDPI (1440x900 @2x) Marketing Screenshot Capture for BizApps Referrals.
 * Authenticates via local dev auth as Claire Dubois (claire.dubois@morecheese.org, CD)
 * and captures 8 crisp PNGs under docs/images/readme/ with zero console errors.
 */
import { execFileSync } from 'node:child_process';
import { mkdirSync, statSync, existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(__dirname, '..');
const OUT_DIR = join(REPO_ROOT, 'docs', 'images', 'readme');
const WORK_DIR = '/tmp/pw-pod2-work';
mkdirSync(OUT_DIR, { recursive: true });
mkdirSync(WORK_DIR, { recursive: true });

const BASE_URL = process.env.MJ_EXPLORER_URL ?? 'http://localhost:4207';
const SESSION = process.env.PW_SESSION ?? 'pod2-pw';
const PW_BIN = process.env.PLAYWRIGHT_CLI_BIN ??
  (existsSync('/Users/amith/.nvm/versions/node/v20.20.1/bin/playwright-cli')
    ? '/Users/amith/.nvm/versions/node/v20.20.1/bin/playwright-cli'
    : 'playwright-cli');

const args = process.argv.slice(2);
const SKIP_CHAT_LLM = args.includes('--skip-chat');
const onlyArg = args.includes('--only') ? args[args.indexOf('--only') + 1] : null;
const onlySet = onlyArg ? new Set(onlyArg.split(',').map((n) => Number(n.trim()))) : null;
const shouldRun = (num) => !onlySet || onlySet.has(num);

function pw(...cmdArgs) {
  return execFileSync(PW_BIN, [`-s=${SESSION}`, ...cmdArgs], {
    cwd: WORK_DIR,
    encoding: 'utf8',
    timeout: 180_000,
    stdio: ['ignore', 'pipe', 'pipe'],
  });
}

function assertZeroConsoleErrors(label) {
  const out = pw('console', 'error');
  const lines = out.split(/\r?\n/).filter((l) => /\[ERROR\]|Error:/i.test(l) && !/favicon\.ico/i.test(l));
  if (lines.length > 0) {
    throw new Error(`[${label}] Browser console errors detected:\n${lines.join('\n')}`);
  }
}

const shots = [];
async function recordShot(filename, caption) {
  const fullPath = join(OUT_DIR, filename);
  const bytes = statSync(fullPath).size;
  const kb = Math.round(bytes / 1024);
  shots.push({ filename, caption, kb });
  console.log(`  ✔ ${filename} (${kb} KB) — ${caption}`);
}

const navToTab = (label) => `
  const direct = page.getByRole('link', { name: new RegExp('^' + '${label}'.replace(/[.*+?^\${}()|[\\]\\\\]/g, '\\\\$&') + '$', 'i') }).first();
  const directBtn = page.getByRole('button', { name: new RegExp('^' + '${label}'.replace(/[.*+?^\${}()|[\\]\\\\]/g, '\\\\$&') + '$', 'i') }).first();
  if (await direct.isVisible().catch(() => false)) {
    await direct.click();
  } else if (await directBtn.isVisible().catch(() => false)) {
    await directBtn.click();
  } else {
    const moreBtn = page.locator('button:has-text("More"), [role="button"]:has-text("More")').first();
    if (await moreBtn.isVisible().catch(() => false)) {
      await moreBtn.click();
      await page.waitForTimeout(600);
    }
    await page.getByText('${label}', { exact: false }).first().click();
  }
`;

async function main() {
  console.log(`\n=== BizApps Referrals README Screenshot Capture (${BASE_URL}) ===`);
  console.log(`Output: ${OUT_DIR}\n`);

  try { pw('close'); } catch { /* ignore */ }

  try {
    pw('open', `${BASE_URL}/app/referrals`);
    pw('resize', '1440', '900');

    // Wait for Explorer shell + Referrals app to load cleanly as Claire Dubois
    pw('run-code', `async page => {
      await page.setViewportSize({ width: 1440, height: 900 });
      await page.waitForFunction(() => {
        const t = document.body.innerText || '';
        return t.includes('Seeker Intake') || t.includes('Pro Lead Inbox') || t.includes('Referrals');
      }, { timeout: 60000 });
      await page.waitForTimeout(3500);
    }`);

    // 1. Ops Telemetry (Hero)
    if (shouldRun(1)) {
      pw('run-code', `async page => {
        ${navToTab('Ops Telemetry')}
        await page.waitForTimeout(4500);
        await page.screenshot({ path: '${join(OUT_DIR, '01-referrals-ops-telemetry.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('01-referrals-ops-telemetry');
      await recordShot('01-referrals-ops-telemetry.png', 'Ops Telemetry — ICF Referral KPIs, Cascade Throughput & SLA Compliance');
    }

    // 2. Seeker Intake
    if (shouldRun(2)) {
      pw('run-code', `async page => {
        ${navToTab('Seeker Intake')}
        await page.waitForTimeout(4000);
        await page.screenshot({ path: '${join(OUT_DIR, '02-referrals-seeker-intake.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('02-referrals-seeker-intake');
      await recordShot('02-referrals-seeker-intake.png', 'Seeker Intake — Guided Specialist Matching & Conflict Screening');
    }

    // 3. Pro Lead Inbox (Claire Dubois live incoming offers)
    if (shouldRun(3)) {
      pw('run-code', `async page => {
        ${navToTab('Pro Lead Inbox')}
        await page.waitForTimeout(4500);
        await page.screenshot({ path: '${join(OUT_DIR, '03-referrals-pro-lead-inbox.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('03-referrals-pro-lead-inbox');
      await recordShot('03-referrals-pro-lead-inbox.png', 'Pro Lead Inbox — Claire Dubois Live Incoming Referral Offers & SLA Countdowns');
    }

    // 4. Directory & Pros (Verified Specialists & Credentials)
    if (shouldRun(4)) {
      pw('run-code', `async page => {
        ${navToTab('Directory & Pros')}
        await page.waitForTimeout(4500);
        await page.screenshot({ path: '${join(OUT_DIR, '04-referrals-directory-pros.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('04-referrals-directory-pros');
      await recordShot('04-referrals-directory-pros.png', 'Verified Directory & Pros — ICF Specialists, Licenses, Credentials & Capacity');
    }

    // 5. Escalations Console
    if (shouldRun(5)) {
      pw('run-code', `async page => {
        ${navToTab('Escalations')}
        await page.waitForTimeout(4500);
        await page.screenshot({ path: '${join(OUT_DIR, '05-referrals-escalations.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('05-referrals-escalations');
      await recordShot('05-referrals-escalations.png', 'Escalation Console — SLA Warnings, Conflict Cascades & AI Advisor Rationale');
    }

    // 6. Reciprocity Scorecard
    if (shouldRun(6)) {
      pw('run-code', `async page => {
        ${navToTab('Reciprocity')}
        await page.waitForTimeout(4500);
        await page.screenshot({ path: '${join(OUT_DIR, '06-referrals-reciprocity.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('06-referrals-reciprocity');
      await recordShot('06-referrals-reciprocity.png', 'Reciprocity Scorecard — Q4 ICF Give/Receive Balance & Attributed Fees');
    }

    // 7. Report Gallery
    if (shouldRun(7)) {
      pw('run-code', `async page => {
        ${navToTab('Report Gallery')}
        await page.waitForTimeout(4500);
        await page.screenshot({ path: '${join(OUT_DIR, '07-referrals-report-gallery.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('07-referrals-report-gallery');
      await recordShot('07-referrals-report-gallery.png', 'Report Gallery — Referral Conversion, SLA & Outcome Attribution Analytics');
    }

    // 8. Chief of Staff AI Referrals Briefing (/app/chat)
    if (shouldRun(8) && !SKIP_CHAT_LLM) {
      pw('goto', `${BASE_URL}/app/chat`);
      pw('run-code', `async page => {
        await page.waitForTimeout(4500);
        const newBtn = page.locator('button[title*="New"], button:has-text("New Conversation"), button:has-text("New Chat"), [aria-label*="New conversation"]').first();
        if (await newBtn.isVisible().catch(() => false)) {
          await newBtn.click().catch(() => {});
          await page.waitForTimeout(1500);
        }
        const prompt = '@Chief of Staff Give me a concise executive briefing in markdown bullets of our International Cheese Federation (ICF) referral pipeline: list our routed urgent referrals (with request numbers), highlight our open SLA warning and conflict-rejected cascade, and identify the top-ranked specialist on the Q4 reciprocity scorecard. Do not modify any records.';
        const input = page.locator('textarea, [contenteditable="true"]').first();
        await input.waitFor({ state: 'visible', timeout: 20000 });
        await input.click();
        await input.fill(prompt);
        await page.waitForTimeout(400);
        await input.press('Control+Enter').catch(() => {});
        await page.waitForTimeout(400);
        const rem = await input.inputValue().catch(() => '');
        if (rem.length > 10) await input.press('Enter').catch(() => {});
        await page.waitForTimeout(12000);
        await page.waitForFunction(() => {
          const text = document.body.innerText || '';
          const hasSpinner = document.querySelectorAll('.fa-spin, .fa-spinner').length > 0;
          const working =
            hasSpinner ||
            text.includes('The agent is working') ||
            text.includes('Analyzing results') ||
            text.includes('thinking through') ||
            text.includes('Executing');
          const hasGroundedFacts = /ICF-REF-2026-001/i.test(text) && (/Astrid|Claire|Marco/i.test(text));
          return !working && hasGroundedFacts;
        }, { timeout: 120000 }).catch(() => {});
        await page.waitForTimeout(3000);
        await page.screenshot({ path: '${join(OUT_DIR, '08-chief-of-staff-ai-referrals.png')}', scale: 'device', type: 'png' });
      }`);
      assertZeroConsoleErrors('08-chief-of-staff-ai-referrals');
      await recordShot('08-chief-of-staff-ai-referrals.png', 'Chief of Staff AI Referrals Copilot — Live Grounded ICF Pipeline & SLA Briefing');
    }

    console.log(`\nCaptured ${shots.length} screenshots cleanly (0 console errors).\n`);
  } finally {
    try { pw('close'); } catch { /* ignore */ }
  }
}

main().catch((err) => {
  console.error('[Screenshots] FATAL:', err);
  process.exit(1);
});
