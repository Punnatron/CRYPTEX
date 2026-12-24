# CRYPTEX 2.0 Development Changelog

This log records incremental, reviewable development milestones. It distinguishes committed code from features that are still planned or not yet tested against a live database.

## 2026-12-25 — Travel Rule foundation

### Added
- Additive migration for a scoped, versioned Travel Rule policy catalogue.
- Separate CEX reference profile and ICO Portal draft consultation profile.
- Travel Rule case records linked to existing CRYPTEX transactions.
- Wallet custody classification without changing the existing address ownership semantics.
- Wallet ownership verification records that exclude seed phrases and private keys.
- Encrypted Travel Rule message envelopes and workflow event records.
- RLS policies and least-privilege grants for the new tables.
- Foundation design note and read-only smoke-test plan.
- Database-enforced workflow transitions and automatic event capture for cases and linked wallet proofs.
- Server-side approval gate requiring complete data, clear screening, classified linked wallets and verified self-hosted wallet control.
- Staff-only React Travel Rule review queue, draft-case creation, assessment controls and reviewer actions.
- Route-level and RLS-level access restriction to ADMIN and AML_ANALYST.
- GitHub Actions workflow for Oxlint, Vite production build and isolated PostgreSQL migration smoke tests.
- CI fixture simulating Supabase JWT-backed ADMIN/CUSTOMER roles, with integration tests for RLS isolation, automatic events, allowed state transitions and approval prerequisites.

### Not yet implemented
- Cryptographic wallet signature verification and real provider screening.
- Server-side encryption/decryption and real Travel Rule message transport.
- Wallet signature verification.
- Live sanctions/KYT provider integration or Travel Rule network transport.

### Validation status
- Existing CRYPTEX schema, RLS helpers, frontend routes and Chat Edge Function inspected.
- Three additive migrations and the staff UI are committed to the feature branch.
- The SQL migrations have not yet been executed against the user's Supabase project.
- Run migrations and the read-only smoke test in a separate development Supabase project before considering deployment.
- Frontend lint/build verification passed on GitHub Actions before the PostgreSQL test job was added.
- PostgreSQL migration, RLS and state-transition tests are queued for the next branch push.
