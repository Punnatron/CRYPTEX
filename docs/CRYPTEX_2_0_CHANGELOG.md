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

### Not yet implemented
- React review queue and case creation interface.
- Policy-driven required-field validation.
- Automatic event capture and strict state-transition validation.
- Wallet signature verification.
- Live sanctions/KYT provider integration or Travel Rule network transport.

### Validation status
- Source schema and application architecture inspected.
- Migration committed to the feature branch.
- The SQL migration has not yet been executed against the user's Supabase project. Run it in a separate development project and pass the smoke test before considering deployment.
