# CRYPTEX 2.0 — Travel Rule Foundation Test Plan

## Test environment

Use a dedicated development Supabase project populated with the CRYPTEX demo schema. Do not run migrations against the deployed demonstration database until a backup and a separate migration test have passed.

Apply the original CRYPTEX schema and its required KYC/RLS migrations first. Then apply:

`supabase/migrations/20261225000100_travel_rule_foundation.sql`

Run the read-only smoke test:

`supabase/tests/travel_rule_foundation_smoke.sql`

## Foundation test cases

| ID | Scenario | Expected result |
|---|---|---|
| TR-001 | Run migration on a supported CRYPTEX schema | Five Travel Rule tables and `wallet_type` are created |
| TR-002 | Run migration a second time | `IF NOT EXISTS` and guarded constraints avoid duplicate-object failure; no existing records are deleted |
| TR-003 | Inspect existing `ownership_type` values | Original ownership meaning and values remain unchanged |
| TR-004 | Inspect new `wallet_type` values | Only HOSTED, SELF_HOSTED, UNKNOWN or NOT_APPLICABLE are accepted |
| TR-005 | Inspect CEX policy profile | Status is CONFIG_REQUIRED; threshold is NULL; enforcement is false |
| TR-006 | Inspect ICO Portal consultation profile | Scope is ICO_PORTAL; status is DRAFT; THB 30,000 is a reference threshold; enforcement is false |
| TR-007 | Attempt an invalid wallet type | Database CHECK constraint rejects the value |
| TR-008 | Create case with an unknown transaction ID | Foreign-key constraint rejects the case |
| TR-009 | Create duplicate case for one transaction | Unique constraint rejects the duplicate |
| TR-010 | Create a case as active ADMIN/AML_ANALYST using own actor ID | RLS allows the insert |
| TR-011 | Create a case with another user's actor ID | RLS rejects the insert |
| TR-012 | Read compliance cases as CUSTOMER/KYC_OFFICER | RLS returns no rows |
| TR-013 | Delete a compliance case as authenticated staff | Table privilege denies deletion |
| TR-014 | Insert a message with an empty ciphertext | Database CHECK constraint rejects the row |
| TR-015 | Insert malformed SHA-256 text | Database CHECK constraint rejects the row |
| TR-016 | Store a plaintext identity payload in the ciphertext field | Application-level test must fail; database cannot identify arbitrary plaintext reliably |
| TR-017 | Verify wallet proof storage | Only a nonce hash, digest, key version and encrypted proof are stored; no seed phrase/private key exists in the data model |
| TR-018 | Inspect Travel Rule events | Authenticated client can read/append own-actor events but cannot update/delete existing events in this initial migration |

## Evaluation metrics for later workflow implementation

- **Data completeness rate:** required fields present / required fields expected.
- **Screening coverage:** cases successfully screened / cases submitted for screening.
- **Ownership verification completion:** verified cases / cases requiring proof.
- **False-positive rate:** benign test cases flagged / all benign test cases.
- **Review turnaround:** median time between case creation and decision.
- **Audit traceability:** percentage of state transitions with a corresponding event record.

These are prototype evaluation metrics, not regulatory certification criteria.

## Known gaps before the feature is considered complete

- Policy-driven field validation is not implemented yet.
- Screening provider integration is not implemented.
- Wallet signatures are not cryptographically verified yet.
- State-transition rules and automatic event capture must be added in a follow-up migration.
- Real Travel Rule message transport is not implemented.
- Retention and deletion workflows require a documented legal basis and review.
