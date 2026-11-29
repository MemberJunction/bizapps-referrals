---
name: refresh-readme-screenshots
description: Re-seed the public-safe International Cheese Federation (ICF) More Cheese showcase dataset for BizApps Referrals, run live integration verification, and recapture all 8 HiDPI marketing screenshots for README.md and docs/SHOWCASE_GUIDE.md.
---

# Refresh README Screenshots — BizApps Referrals

Use this skill whenever Referrals' Angular workspace, matching engine, escalations console, reciprocity scorecard, or Chief of Staff skill changes and `docs/images/readme/` needs refreshing.

## Mandatory Guardrails

1. **Public-Safe Persona Only**: Authenticate `MJExplorer` as **Claire Dubois** (`claire.dubois@morecheese.org`, avatar `CD`). Never include personal or proprietary data in any seed record, prompt, or screenshot.
2. **Idempotent Seeding First**: Always run `pnpm run seed:showcase` before capturing so deterministic ICF specialists, credentials, cascade referrals, escalations, and reciprocity snapshots are present.
3. **Zero Console Errors & Visual Verification**: Visually inspect every PNG (`01-*.png`..`08-*.png`) before committing, verifying 0 console errors, crisp layout at `1440×900 @2x`, and `< 500 KB` file size.

## Workflow

```bash
# 1. Seed idempotent ICF showcase data
pnpm run seed:showcase

# 2. Verify live CRUD, GraphQL wire permissions & Chief of Staff skill
pnpm run test:integration:live

# 3. Capture all 8 HiDPI screenshots (or subset via --only)
MJ_EXPLORER_URL=http://localhost:4207 pnpm run screenshots:refresh
```

See [`docs/README_SCREENSHOTS_PLAYBOOK.md`](../../../docs/README_SCREENSHOTS_PLAYBOOK.md) for the full shot manifest.
