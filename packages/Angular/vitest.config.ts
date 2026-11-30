import { existsSync, realpathSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vitest/config';

const requireFromPkg = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const repoRootPkg = resolve(here, '../../package.json');
const parentRootPkg = resolve(here, '../../../package.json');
const joinedRootPkg = resolve(here, '../../../../package.json');
const resolvers = [
  requireFromPkg,
  ...(existsSync(repoRootPkg) ? [createRequire(repoRootPkg)] : []),
  ...(existsSync(parentRootPkg) ? [createRequire(parentRootPkg)] : []),
  ...(existsSync(joinedRootPkg) ? [createRequire(joinedRootPkg)] : []),
];

// Pin Angular framework & MJ singleton packages to a single canonical realpath across Vitest.
// In multi-repo pnpm workspaces (such as CI's `mj-next-workspace` where `@memberjunction/ng-shared`
// and `@memberjunction/ui-primitives-core` resolve from sibling `MJ/` with a different
// peer-dependency hash for `@angular/core` and `.npmrc` omits `public-hoist-pattern`),
// unaliased imports load separate `@angular/core` or `@memberjunction/global` instances,
// causing TestBed / `inject()` / `ClassFactory` mismatches (NG0203).
const SINGLETON_PACKAGES = [
  '@angular/core',
  '@angular/core/testing',
  '@angular/core/primitives/signals',
  '@angular/core/primitives/di',
  '@angular/core/rxjs-interop',
  '@angular/common',
  '@angular/common/http',
  '@angular/compiler',
  '@angular/elements',
  '@angular/forms',
  '@angular/platform-browser',
  '@angular/platform-browser-dynamic',
  '@angular/platform-browser-dynamic/testing',
  '@angular/platform-browser/animations',
  '@angular/router',
  '@memberjunction/global',
] as const;

function tryResolveCanonical(pkg: string): string | null {
  for (const resolver of resolvers) {
    try {
      return realpathSync(resolver.resolve(pkg));
    } catch {
      // Try fallback resolver if package is not directly under packages/Angular
    }
  }
  return null;
}

function buildExactAliases(packages: readonly string[]): Array<{ find: RegExp; replacement: string }> {
  const aliases: Array<{ find: RegExp; replacement: string }> = [];
  for (const pkg of packages) {
    const resolved = tryResolveCanonical(pkg);
    if (resolved) {
      aliases.push({
        find: new RegExp(`^${pkg.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`),
        replacement: resolved,
      });
    }
  }
  return aliases;
}

export default defineConfig({
  resolve: {
    alias: buildExactAliases(SINGLETON_PACKAGES),
    dedupe: [...SINGLETON_PACKAGES, '@memberjunction/core', 'rxjs'],
  },
  test: {
    environment: 'node',
    include: ['src/**/__tests__/**/*.{test,spec}.ts'],
    server: {
      deps: {
        inline: [
          /@memberjunction\/ng-/,
          /@memberjunction\/ui-primitives-core/,
          /@angular\//,
          /\/MJ\/packages\//,
        ],
      },
    },
  },
});
