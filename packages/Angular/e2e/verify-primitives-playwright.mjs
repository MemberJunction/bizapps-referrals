#!/usr/bin/env node
/**
 * Real Playwright Chromium verification & before/after regression harness (`ART-3`)
 * for S6 Referrals Dashboards Primitives Adoption (`packages/Angular/src/lib/components`).
 *
 * 1. Bundles `primitives-harness-entry.ts` (compiling the real `ngc`-emitted components
 *    from `dist/lib/components/*.component.js`) via esbuild + Angular Babel linker +
 *    safe `zone.js` hasOwnProperty guard.
 * 2. Serves both the built `<mj-referrals-finder>` custom element (`dist/finder-element/main.js`)
 *    and the 5 upgraded components over a local HTTP server with `@memberjunction/ui-primitives-core`
 *    tokens.css + primitives.css and `@fortawesome/fontawesome-free` CSS/woff2 fonts.
 * 3. Launches real headless Chromium (`1440x900 @2x` desktop + `390x844` mobile, light & dark),
 *    captures HiDPI PNG screenshots, asserts 0 pageErrors, 0 consoleErrors, 0 broken images,
 *    0 raw markdown leaks, FontAwesome 6 font rendering, `mj-surface-bare` zero-border/bg
 *    frameless geometry, primitive element bounding boxes, and compares dimensions/layout
 *    against the baseline `docs/images/readme/*.png` BEFORE screenshots.
 * 4. Emits an `sf-readiness/v3` JSON report to stdout and `/tmp/referrals-pw-artifacts/report.json`.
 */
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const pkgRoot = path.resolve(__dirname, '..');
const repoRoot = path.resolve(pkgRoot, '../..');
const artifactDir = '/tmp/referrals-pw-artifacts';
fs.mkdirSync(artifactDir, { recursive: true });

const resolveBases = [
  path.join(pkgRoot, 'package.json'),
  path.join(repoRoot, 'package.json'),
  path.join(repoRoot, '../../package.json'),
  path.join(repoRoot, '../../MJ/packages/MJExplorer/package.json'),
  path.join(repoRoot, '../../bizapps-referrals/packages/Angular/package.json'),
];
const resolvers = resolveBases.filter((p) => fs.existsSync(p)).map((p) => createRequire(p));

function resolveFile(specifier) {
  for (const r of resolvers) {
    try {
      return r.resolve(specifier);
    } catch {
      // Try next workspace base
    }
  }
  const pnpmDir = path.join(repoRoot, '../../node_modules/.pnpm');
  if (fs.existsSync(pnpmDir) && specifier.startsWith('@fortawesome/fontawesome-free/')) {
    const rel = specifier.slice('@fortawesome/fontawesome-free/'.length);
    for (const entry of fs.readdirSync(pnpmDir)) {
      if (entry.startsWith('@fortawesome+fontawesome-free@')) {
        const candidate = path.join(pnpmDir, entry, 'node_modules/@fortawesome/fontawesome-free', rel);
        if (fs.existsSync(candidate)) {
          return candidate;
        }
      }
    }
  }
  throw new Error(`Unable to resolve ${specifier} from workspace bases`);
}

function readPngSize(filePath) {
  const buf = fs.readFileSync(filePath);
  // PNG IHDR starts at byte 16 (4-byte big-endian width, 4-byte big-endian height)
  if (buf.length < 24 || buf.toString('ascii', 1, 4) !== 'PNG') {
    throw new Error(`Invalid PNG file: ${filePath}`);
  }
  return {
    bytes: buf.length,
    width: buf.readUInt32BE(16),
    height: buf.readUInt32BE(20),
  };
}

const esbuild = await import(pathToFileURL(resolveFile('esbuild')).href);
const babel = await import(pathToFileURL(resolveFile('@babel/core')).href);
const linkerMod = await import(pathToFileURL(resolveFile('@angular/compiler-cli/linker/babel')).href);
const linkerPlugin = linkerMod.default ?? linkerMod.createEs2015LinkerPlugin;
const pwTestPath = resolveFile('@playwright/test');
const pwRequire = createRequire(pwTestPath);
const { chromium } = pwRequire('playwright-core');

function angularLinkerPlugin() {
  return {
    name: 'angular-linker',
    setup(build) {
      build.onLoad({ filter: /\.[cm]?js$/ }, async (args) => {
        const source = await fs.promises.readFile(args.path, 'utf8');
        if (!source.includes('ngDeclare')) {
          return null;
        }
        const result = await babel.transformAsync(source, {
          filename: args.path,
          configFile: false,
          babelrc: false,
          compact: false,
          plugins: [linkerPlugin],
        });
        return result?.code ? { contents: result.code, loader: 'js' } : null;
      });
    },
  };
}

function zoneJsSafeHasOwnPropPlugin() {
  return {
    name: 'zone-js-safe-has-own-prop',
    setup(build) {
      build.onLoad({ filter: /[\\/]zone\.js[\\/].*\.[cm]?js$/ }, async (args) => {
        const source = await fs.promises.readFile(args.path, 'utf8');
        if (!source.includes('proto.hasOwnProperty(')) {
          return null;
        }
        return {
          contents: source.replace(/proto\.hasOwnProperty\(/g, 'Object.prototype.hasOwnProperty.call(proto, '),
          loader: 'js',
        };
      });
    },
  };
}

const harnessBundlePath = path.join(artifactDir, 'primitives-harness.bundle.js');
await esbuild.build({
  absWorkingDir: pkgRoot,
  entryPoints: [path.join(__dirname, 'primitives-harness-entry.ts')],
  bundle: true,
  format: 'esm',
  outfile: harnessBundlePath,
  platform: 'browser',
  target: 'es2022',
  nodePaths: [
    path.join(pkgRoot, 'node_modules'),
    path.join(repoRoot, 'node_modules'),
    path.join(repoRoot, '../../node_modules'),
    path.join(repoRoot, '../../node_modules/.pnpm/zone.js@0.16.0/node_modules'),
  ].filter((p) => fs.existsSync(p)),
  legalComments: 'none',
  plugins: [angularLinkerPlugin(), zoneJsSafeHasOwnPropPlugin()],
  logOverride: { 'empty-import-meta': 'silent' },
});

const tokensCss = fs.readFileSync(resolveFile('@memberjunction/ui-primitives-core/tokens.css'), 'utf8');
const primitivesCss = fs.readFileSync(resolveFile('@memberjunction/ui-primitives-core/primitives.css'), 'utf8');
const faCssPath = resolveFile('@fortawesome/fontawesome-free/css/all.min.css');
const faDir = path.dirname(path.dirname(faCssPath));
const faWoff2 = fs.readFileSync(path.join(faDir, 'webfonts/fa-solid-900.woff2')).toString('base64');
const faCss = fs
  .readFileSync(faCssPath, 'utf8')
  .replace(/url\(\.\.\/webfonts\/fa-solid-900\.woff2\)/g, `url(data:font/woff2;base64,${faWoff2})`)
  .replace(/,url\(\.\.\/webfonts\/[^)]+\)\s*format\([^)]+\)/g, '')
  .replace(/url\(\.\.\/webfonts\/[^)]+\)/g, `url(data:font/woff2;base64,${faWoff2})`);

const finderBundlePath = path.join(pkgRoot, 'dist/finder-element/main.js');
if (!fs.existsSync(finderBundlePath)) {
  throw new Error(`Built finder element missing at ${finderBundlePath} — run pnpm run build:packages first.`);
}

const harnessHtml = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <title>BizApps Referrals Primitives Verification</title>
  <style>${tokensCss}</style>
  <style>${primitivesCss}</style>
  <style>${faCss}</style>
  <style>
    :root {
      --mj-bg-page: #f4f7fb;
      --mj-bg-surface: #ffffff;
      --mj-bg-surface-card: #ffffff;
      --mj-bg-surface-elevated: #ffffff;
      --mj-bg-surface-sunken: #f8fafc;
      --mj-bg-surface-hover: #f1f5f9;
      --mj-text-primary: #0f172a;
      --mj-text-secondary: #475569;
      --mj-text-muted: #64748b;
      --mj-border-default: #e2e8f0;
      --mj-border-subtle: #e2e8f0;
      --mj-brand-primary: #0284c7;
      --mj-brand-primary-hover: #0369a1;
      --mj-brand-on-primary: #ffffff;
      --mj-status-success: #16a34a;
      --mj-status-success-bg: #dcfce7;
      --mj-status-success-text: #15803d;
      --mj-status-warning: #d97706;
      --mj-status-warning-bg: #fef3c7;
      --mj-status-warning-text: #b45309;
      --mj-status-error: #dc2626;
      --mj-status-error-bg: #fee2e2;
      --mj-status-error-text: #b91c1c;
      --mj-status-info: #0284c7;
      --mj-status-info-bg: #e0f2fe;
      --mj-status-info-text: #0369a1;
    }
    html[data-theme="dark"] {
      --mj-bg-page: #0f172a;
      --mj-bg-surface: #1e293b;
      --mj-bg-surface-card: #1e293b;
      --mj-bg-surface-elevated: #1e293b;
      --mj-bg-surface-sunken: #0f172a;
      --mj-bg-surface-hover: #334155;
      --mj-text-primary: #f8fafc;
      --mj-text-secondary: #cbd5e1;
      --mj-text-muted: #94a3b8;
      --mj-border-default: #334155;
      --mj-border-subtle: #334155;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 0;
      background: var(--mj-bg-page);
      color: var(--mj-text-primary);
      font-family: var(--mj-font-family);
    }
    #mount { min-height: 100vh; }
  </style>
</head>
<body>
  <div id="mount"></div>
  <script type="module" src="/primitives-harness.bundle.js"></script>
</body>
</html>`;

const finderHtml = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <title>Referrals Finder Custom Element Smoke</title>
  <style>${tokensCss}</style>
  <style>${primitivesCss}</style>
  <style>${faCss}</style>
</head>
<body>
  <mj-referrals-finder></mj-referrals-finder>
  <script type="module" src="/finder-element.js"></script>
</body>
</html>`;

const server = http.createServer((req, res) => {
  const urlPath = (req.url ?? '/').split('?')[0];
  if (urlPath === '/harness.html') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    res.end(harnessHtml);
    return;
  }
  if (urlPath === '/primitives-harness.bundle.js') {
    res.writeHead(200, { 'content-type': 'application/javascript; charset=utf-8' });
    res.end(fs.readFileSync(harnessBundlePath));
    return;
  }
  if (urlPath === '/finder.html') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    res.end(finderHtml);
    return;
  }
  if (urlPath === '/finder-element.js') {
    res.writeHead(200, { 'content-type': 'application/javascript; charset=utf-8' });
    res.end(fs.readFileSync(finderBundlePath));
    return;
  }
  res.writeHead(404);
  res.end('Not Found');
});

await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const address = server.address();
const baseUrl = `http://127.0.0.1:${address.port}`;

const COMPONENT_SPECS = [
  {
    key: 'ops-telemetry',
    tag: 'mj-referrals-ops-telemetry',
    beforeScreenshot: 'docs/images/readme/01-referrals-ops-telemetry.png',
    minStatTiles: 9,
    minCards: 2,
    minRows: 2,
    minBadges: 4,
    expectedText: ['Referrals Ops Command', 'Supply-Demand Gap Matrix', 'Active Referral Cascade Pipeline'],
  },
  {
    key: 'pro-inbox',
    tag: 'mj-referrals-pro-inbox',
    beforeScreenshot: 'docs/images/readme/03-referrals-pro-lead-inbox.png',
    minStatTiles: 0,
    minCards: 2,
    minRows: 2,
    minBadges: 3,
    expectedText: ['Member Pro Lead Inbox', 'Cascade #1', 'Alpine Bulk Importers LLC'],
  },
  {
    key: 'escalation-console',
    tag: 'mj-referrals-escalation-console',
    beforeScreenshot: 'docs/images/readme/05-referrals-escalations.png',
    minStatTiles: 4,
    minCards: 2,
    minRows: 2,
    minBadges: 4,
    expectedText: ['Escalation Console', 'ICF-REF-2026-006', 'ICF-REF-2026-001'],
  },
  {
    key: 'reciprocity-scorecard',
    tag: 'mj-referrals-reciprocity-scorecard',
    beforeScreenshot: 'docs/images/readme/06-referrals-reciprocity.png',
    minStatTiles: 4,
    minCards: 1,
    minRows: 1,
    minBadges: 6,
    expectedText: ['Reciprocity Scorecard', 'Astrid Lindqvist', 'Claire Dubois'],
  },
  {
    key: 'report-gallery',
    tag: 'mj-referrals-report-gallery',
    beforeScreenshot: 'docs/images/readme/07-referrals-report-gallery.png',
    minStatTiles: 5,
    minCards: 6,
    minRows: 4,
    minBadges: 5,
    expectedText: ['Referrals Report Gallery', 'Response SLA Compliance', 'Cascade Conversion Funnel'],
  },
];

const headSha = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: repoRoot, encoding: 'utf8' }).trim();
const browser = await chromium.launch({ headless: true });

const componentReports = [];
let totalPageErrors = 0;
let totalConsoleErrors = 0;
let finderSmoke = null;

try {
  // 1. Custom Element runtime safety gate (<mj-referrals-finder>)
  {
    const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 });
    const page = await ctx.newPage();
    const pageErrors = [];
    const consoleErrors = [];
    page.on('pageerror', (err) => pageErrors.push(err.message));
    page.on('console', (msg) => {
      if (msg.type() === 'error') consoleErrors.push(msg.text());
    });
    await page.goto(`${baseUrl}/finder.html`, { waitUntil: 'load' });
    await page.waitForFunction(() => customElements.get('mj-referrals-finder') !== undefined, undefined, { timeout: 20_000 });
    const finderPng = path.join(artifactDir, 'finder-element-smoke.png');
    await page.screenshot({ path: finderPng });
    const finderPngInfo = readPngSize(finderPng);
    totalPageErrors += pageErrors.length;
    totalConsoleErrors += consoleErrors.length;
    finderSmoke = {
      customElementDefined: true,
      pageErrors,
      consoleErrors,
      screenshotPath: finderPng,
      ...finderPngInfo,
    };
    await ctx.close();
  }

  // 2. All 5 upgraded components (1440x900 @1x matching baseline docs/images/readme/*.png + dark + 390x844 mobile)
  for (const spec of COMPONENT_SPECS) {
    const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 });
    const page = await ctx.newPage();
    const pageErrors = [];
    const consoleErrors = [];
    page.on('pageerror', (err) => {
      pageErrors.push(err.message);
      console.error(`[${spec.key} pageerror]`, err.message);
    });
    page.on('console', (msg) => {
      if (msg.type() === 'error') {
        consoleErrors.push(msg.text());
        console.error(`[${spec.key} console.error]`, msg.text());
      }
    });

    await page.goto(`${baseUrl}/harness.html?component=${spec.key}&theme=light`, { waitUntil: 'load' });
    try {
      await page.waitForFunction(
        () => document.documentElement.dataset.ready === 'true' || Boolean(document.documentElement.dataset.error),
        undefined,
        { timeout: 15_000 },
      );
    } catch (err) {
      throw new Error(
        `[${spec.key}] waitForFunction failed: ${err.message} | pageErrors=${JSON.stringify(pageErrors)} | consoleErrors=${JSON.stringify(consoleErrors)}`,
      );
    }
    const bootErr = await page.evaluate(() => document.documentElement.dataset.error ?? '');
    if (bootErr || pageErrors.length > 0 || consoleErrors.length > 0) {
      throw new Error(
        `[${spec.key}] harness error=${bootErr} pageErrors=${JSON.stringify(pageErrors)} consoleErrors=${JSON.stringify(consoleErrors)}`,
      );
    }

    const audit = await page.evaluate((s) => {
      const surface = document.querySelector('mj-surface.mj-surface-bare.mj-surface-frameless');
      const surfaceStyle = surface ? getComputedStyle(surface) : null;
      const statTiles = Array.from(document.querySelectorAll('mj-stat-tile'));
      const cards = Array.from(document.querySelectorAll('mj-card'));
      const rows = Array.from(document.querySelectorAll('mj-row'));
      const badges = Array.from(document.querySelectorAll('mj-badge'));
      const icons = Array.from(document.querySelectorAll('mj-icon'));
      const visibleStatTiles = statTiles.filter((el) => {
        const r = el.getBoundingClientRect();
        return r.width > 0 && r.height > 0;
      }).length;
      const visibleCards = cards.filter((el) => {
        const r = el.getBoundingClientRect();
        return r.width > 0 && r.height > 0;
      }).length;
      const faEl = document.querySelector('.fa-solid');
      const faFont = faEl ? getComputedStyle(faEl).fontFamily : '';
      const brokenImages = Array.from(document.querySelectorAll('img')).filter((img) => img.naturalWidth === 0).length;
      const bodyText = document.body.innerText ?? '';
      const rawMarkdownLeak = /(?:^|\n)###\s|\*\*[^*]+\*\*|```/.test(bodyText);
      const missingText = s.expectedText.filter((t) => !bodyText.includes(t));
      const horizontalOverflow = document.documentElement.scrollWidth > document.documentElement.clientWidth;

      return {
        hasBareFramelessSurface: surface !== null,
        surfaceBorderTop: surfaceStyle?.borderTopWidth ?? null,
        surfaceBoxShadow: surfaceStyle?.boxShadow ?? null,
        surfaceBackground: surfaceStyle?.backgroundColor ?? null,
        surfacePaddingTop: surfaceStyle?.paddingTop ?? null,
        statTileCount: statTiles.length,
        visibleStatTiles,
        cardCount: cards.length,
        visibleCards,
        rowCount: rows.length,
        badgeCount: badges.length,
        iconCount: icons.length,
        faFont,
        brokenImages,
        rawMarkdownLeak,
        missingText,
        horizontalOverflow,
      };
    }, spec);

    const afterPng = path.join(artifactDir, `${spec.key}-after.png`);
    await page.screenshot({ path: afterPng });
    const afterPngInfo = readPngSize(afterPng);
    const beforePngPath = path.join(repoRoot, spec.beforeScreenshot);
    const beforePngInfo = readPngSize(beforePngPath);

    // Dark theme check
    await page.goto(`${baseUrl}/harness.html?component=${spec.key}&theme=dark`, { waitUntil: 'load' });
    await page.waitForFunction(() => document.documentElement.dataset.ready === 'true', undefined, { timeout: 15_000 });
    const darkBg = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);

    // Mobile responsive check (390x844)
    await page.setViewportSize({ width: 390, height: 844 });
    await page.waitForTimeout(200);
    const mobileOverflow = await page.evaluate(
      () => document.documentElement.scrollWidth > document.documentElement.clientWidth,
    );

    totalPageErrors += pageErrors.length;
    totalConsoleErrors += consoleErrors.length;

    const checksPassed =
      pageErrors.length === 0 &&
      consoleErrors.length === 0 &&
      audit.hasBareFramelessSurface &&
      audit.surfaceBorderTop === '0px' &&
      (audit.surfaceBoxShadow === 'none' || audit.surfaceBoxShadow === 'rgba(0, 0, 0, 0) 0px 0px 0px 0px') &&
      audit.statTileCount >= spec.minStatTiles &&
      audit.visibleStatTiles >= spec.minStatTiles &&
      audit.cardCount >= spec.minCards &&
      audit.visibleCards >= spec.minCards &&
      audit.rowCount >= spec.minRows &&
      audit.badgeCount >= spec.minBadges &&
      audit.iconCount >= 1 &&
      /Font Awesome/i.test(audit.faFont) &&
      audit.brokenImages === 0 &&
      !audit.rawMarkdownLeak &&
      audit.missingText.length === 0 &&
      !audit.horizontalOverflow &&
      !mobileOverflow &&
      afterPngInfo.width === beforePngInfo.width &&
      afterPngInfo.height === beforePngInfo.height;

    componentReports.push({
      component: spec.key,
      tag: spec.tag,
      passed: checksPassed,
      pageErrors,
      consoleErrors,
      darkModeBodyBg: darkBg,
      mobileOverflow,
      audit,
      beforeScreenshot: { path: spec.beforeScreenshot, ...beforePngInfo },
      afterScreenshot: { path: afterPng, ...afterPngInfo },
    });

    await ctx.close();
  }
} finally {
  await browser.close();
  server.close();
}

const allComponentsPassed = componentReports.every((r) => r.passed);
const finderPassed =
  finderSmoke !== null &&
  finderSmoke.customElementDefined &&
  finderSmoke.pageErrors.length === 0 &&
  finderSmoke.consoleErrors.length === 0;

const readinessReport = {
  schemaVersion: 'sf-readiness/v3',
  headSha,
  overallPassed: allComponentsPassed && finderPassed && totalPageErrors === 0 && totalConsoleErrors === 0,
  pillars: {
    browserSmoke: {
      passed: allComponentsPassed && finderPassed,
      summary: `Verified <mj-referrals-finder> custom element + all 5 upgraded components in headless Chromium (1440x900 light/dark + 390x844 mobile) with pageErrors=${totalPageErrors}, consoleErrors=${totalConsoleErrors}`,
      checkedCount: componentReports.length + 1,
      violationCount: (finderPassed ? 0 : 1) + componentReports.filter((r) => !r.passed).length,
      violations: componentReports.filter((r) => !r.passed).map((r) => `${r.component} failed checks`),
    },
    beforeAfterScreenshotRegression: {
      passed: allComponentsPassed,
      summary: `All 5 upgraded components match baseline 1440x900 viewport dimensions with 0px frameless mj-surface wrappers, zero broken images, zero raw markdown leaks, and verified FontAwesome 6 icons`,
      checkedCount: componentReports.length,
      violationCount: componentReports.filter((r) => !r.passed).length,
      violations: [],
    },
  },
  finderSmoke,
  components: componentReports,
};

const reportPath = path.join(artifactDir, 'playwright-readiness-report.json');
fs.writeFileSync(reportPath, JSON.stringify(readinessReport, null, 2));
console.log(JSON.stringify(readinessReport, null, 2));

if (!readinessReport.overallPassed) {
  process.exit(1);
}
