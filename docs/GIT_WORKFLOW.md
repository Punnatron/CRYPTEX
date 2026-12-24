# CRYPTEX 2.0 — Development and Git Workflow

## Branch strategy

- `main`: stable academic project and existing live application source.
- `feature/travel-rule-foundation`: incremental Travel Rule development.
- Use a short-lived `fix/*` or `test/*` branch when a change is independent and benefits from separate review.

Do not commit directly to `main` for this feature. Open a pull request when the milestone is ready for review. Keep it as a Draft while implementation or CI is still in progress.

## Commit conventions

Use Conventional Commit-style messages with a clear scope:

- `feat(travel-rule): ...` for user-visible capabilities.
- `fix(travel-rule): ...` for bug fixes.
- `test(travel-rule): ...` for tests and fixtures.
- `docs: ...` for design, setup and changelog updates.
- `ci: ...` for GitHub Actions.

Keep commits focused. A commit should describe one small, reviewable change rather than bundling unrelated work.

## Local development

PowerShell:

```powershell
git clone https://github.com/Punnatron/CRYPTEX.git
cd CRYPTEX
git fetch origin
git switch --track origin/feature/travel-rule-foundation
npm ci
npm run lint
npm run build
npm run dev
```

Do not copy production credentials into a public repository. Use a separate development Supabase project and local `.env.local` values.

## Database migration order

The Travel Rule migrations are additive and must only be tested against a separate development Supabase project that already contains the required CRYPTEX base schema and RLS helper functions.

Apply these files in order through the SQL editor or a reviewed migration workflow:

1. `supabase/migrations/20261225000100_travel_rule_foundation.sql`
2. `supabase/migrations/20261225000200_travel_rule_workflow_integrity.sql`
3. `supabase/migrations/20261225000300_travel_rule_approval_gate.sql`

Then run:

- `supabase/tests/travel_rule_foundation_smoke.sql`
- `supabase/tests/travel_rule_workflow_integration.sql` only in an isolated CI/test database; it creates synthetic records and rolls the test transaction back.

Never run the full course installation SQL over an existing CRYPTEX database. Do not apply these feature migrations to the currently deployed demonstration Supabase project before taking a backup and completing a separate development test.

## GitHub Actions

The `CRYPTEX CI` workflow runs:

1. `npm ci`
2. `npm run lint` (Oxlint)
3. `npm run build` (Vite production build)
4. PostgreSQL 16 test database startup
5. The Travel Rule migrations in order
6. Read-only schema/RLS smoke checks
7. Integration checks for ADMIN/CUSTOMER RLS isolation, automatic events, valid/invalid state transitions and approval prerequisites

The PostgreSQL fixture is a deliberately small test schema that simulates the CRYPTEX identity helpers and Supabase JWT subject claim. It is not a replacement for testing against the complete development schema.

## Review checklist

Before requesting review:

- [ ] Keep the change on the feature branch.
- [ ] Explain the problem and approach in the commit/PR description.
- [ ] Update the development changelog.
- [ ] Add or update automated tests.
- [ ] Confirm Oxlint and Vite build pass.
- [ ] Confirm the PostgreSQL migration and integration jobs pass.
- [ ] State clearly which features are simulated and which are connected to external services.
- [ ] Never include seed phrases, private keys, service-role keys, or real customer KYC data.
