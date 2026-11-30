import { existsSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vitest/config';

const here = dirname(fileURLToPath(import.meta.url));

function resolveLocalPackage(pkgDir: string): string {
  const distEntry = resolve(here, '..', pkgDir, 'dist', 'index.js');
  if (existsSync(distEntry)) {
    return distEntry;
  }
  return resolve(here, '..', pkgDir, 'src', 'index.ts');
}

export default defineConfig({
  resolve: {
    alias: [
      { find: /^@mj-biz-apps\/referrals-entities$/, replacement: resolveLocalPackage('Entities') },
      { find: /^@mj-biz-apps\/referrals-core$/, replacement: resolveLocalPackage('Core') },
      { find: /^@mj-biz-apps\/referrals-entities-server$/, replacement: resolveLocalPackage('EntitiesServer') },
      { find: /^@mj-biz-apps\/referrals-actions$/, replacement: resolveLocalPackage('Actions') },
      { find: /^@mj-biz-apps\/referrals-server$/, replacement: resolveLocalPackage('Server') },
    ],
  },
  test: {
    environment: 'node',
    include: ['src/**/__tests__/**/*.{test,spec}.ts'],
  },
});
