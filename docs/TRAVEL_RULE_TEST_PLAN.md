# CRYPTEX 2.0 — Travel Rule Foundation Test Plan

## Test environment

Use a dedicated development Supabase project populated with the CRYPTEX demo schema. Do not run migrations against the deployed demonstration database until a backup and a separate migration test have passed.

Apply the original CRYPTEX schema and its required KYC/RLS migrations first. Then apply these migrations in order:

1. `supabase/migrations/20261225000100_travel_rule_foundation.sql`
2. `supabase/migrations/20261225000200_travel_rule_workflow_integrity.sql`
3. `supabase/migrations/20261225000300_travel_rule_approval_gate.sql`

Run the read-only smoke test after all three migrations:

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
| TR-018 | Inspect Travel Rule events | Authenticated client can read events but cannot directly insert, update or delete them; database triggers generate the event records |
| TR-019 | Update or delete a wallet proof attempt as authenticated staff | Table privileges deny direct UPDATE/DELETE; a new attempt must be appended |
| TR-020 | Change VASP or party metadata on an existing case | The generated CASE_UPDATED event identifies the changed field names without copying sensitive values into event metadata |
| TR-021 | Update a case through an allowed transition | Database accepts only allow-listed state transitions |
| TR-022 | Attempt to skip from DRAFT to APPROVED | Database rejects the transition |
| TR-023 | Attempt approval with incomplete data | Database rejects approval unless data completeness is COMPLETE |
| TR-024 | Attempt approval when screening is not CLEAR | Database rejects approval |
| TR-025 | Attempt approval with a linked UNKNOWN wallet | Database rejects approval until the wallet is classified |
| TR-026 | Attempt approval with SELF_HOSTED wallet but unverified ownership | Database rejects approval |
| TR-027 | Approve a case with required prototype checks satisfied | Database records reviewer identity, approval timestamp and a status event |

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
- Wallet signature verification is still a future milestone; the VERIFIED status is currently a controlled manual test input, not cryptographic proof.
- Real Travel Rule message transport is not implemented.
- Retention and deletion workflows require a documented legal basis and review.
