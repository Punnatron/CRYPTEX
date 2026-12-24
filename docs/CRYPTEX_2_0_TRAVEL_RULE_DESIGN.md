# CRYPTEX 2.0 — Travel Rule Foundation

## Purpose

This document describes the first additive milestone for evolving CRYPTEX from an academic KYC/AML database prototype into a research-driven digital-asset compliance prototype.

The implementation is a controlled demonstration. It does not execute deposits or withdrawals, transmit Travel Rule messages to a real VASP, screen live sanctions lists, or make legal decisions.

## Existing CRYPTEX components reused

The design extends, rather than replaces, the existing schema:

- `transactions`: the source transaction being reviewed.
- `blockchain_transfers`: optional on-chain transfer metadata associated with a transaction.
- `blockchain_addresses`: known address records.
- `customer_profiles` and `users`: internal customer and staff references.
- `aml_alerts` and investigation views: existing risk-monitoring workflow.
- `audit_logs`: existing administrative audit area.

The existing `blockchain_addresses.ownership_type` has business meaning (`EXCHANGE`, `CUSTOMER`, `THIRD_PARTY`, `UNKNOWN`). It is not the same as wallet custody. The migration therefore adds `wallet_type` rather than changing the old column:

- `HOSTED`: held/managed by a service provider.
- `SELF_HOSTED`: controlled by the customer without a custodial VASP.
- `UNKNOWN`: not yet classified.
- `NOT_APPLICABLE`: not relevant to the transfer.

## New data model

| Table | Purpose | Sensitive-data approach |
|---|---|---|
| `travel_rule_policy_profiles` | Versioned and scoped policy configuration | Public regulatory references and configuration only |
| `travel_rule_transfers` | One review case linked to an existing CRYPTEX transaction | Internal IDs, statuses and THB value snapshot; no raw identity payload |
| `wallet_ownership_verifications` | Records wallet-control verification attempts | Nonce hash and optional encrypted proof; never seed phrase/private key |
| `travel_rule_messages` | Protocol-neutral message envelope | Ciphertext + SHA-256 digest + key version; encryption key remains outside the database |
| `travel_rule_events` | Append-oriented workflow history | Status/event metadata only; no plaintext identity data |

### Relationship overview

```text
transactions
   ├── 0..1 blockchain_transfers
   └── 1 travel_rule_transfers
             ├── 0..N travel_rule_messages
             └── 0..N travel_rule_events

blockchain_addresses
   └── 0..N wallet_ownership_verifications

travel_rule_policy_profiles
   └── 0..N travel_rule_transfers
```

A transaction can have at most one Travel Rule case in this initial model. If later research shows a single transaction must support several separate message legs or counterparties, this cardinality should be revised deliberately rather than silently duplicated.

## Regulatory profile separation

Two seed profiles are intentionally different:

1. `TH_SEC_VASP_TRAVEL_RULE_2027`: a CEX/VASP reference profile with status `CONFIG_REQUIRED`, no threshold value and enforcement disabled. The final applicable notification and exact field-level requirements must be verified before activating it.
2. `TH_SEC_ICO_PORTAL_DRAFT_2026_12`: a draft consultation reference scoped to `ICO_PORTAL`, with a THB 30,000 reference threshold. It is marked `DRAFT` and enforcement is disabled.

The ICO Portal draft threshold must not be reused as a general CEX rule. A consultation draft is not an effective legal requirement. Regulatory settings must be reviewed against the final official text and effective date.

## Security model in this milestone

- RLS is enabled on every new table.
- Only active `ADMIN` and `AML_ANALYST` roles can read/operate the compliance records in this first milestone.
- The actor ID on new records must match the authenticated CRYPTEX user.
- Authenticated clients cannot delete compliance records.
- Message and event records are not updateable by authenticated clients.
- The application must encrypt identity payloads before storing them in `travel_rule_messages`.
- Encryption keys belong in a server-side secret manager/KMS, never in PostgreSQL rows or the browser.
- A signature challenge proves control of a signing key under the supported wallet/signature scheme; it does not prove legal identity or beneficial ownership by itself.
- Never ask a customer to disclose a seed phrase or private key.

The initial migration is a foundation. Before production-like use, add database-side state-transition validation, automatic event capture, server-side encryption/decryption, retention controls, operational monitoring, and independent security review.

## Non-goals

This milestone does not:

- broadcast, receive, or reverse blockchain transactions;
- connect to a production Travel Rule network or messaging protocol;
- perform live sanctions/PEP/adverse-media screening;
- apply the ICO Portal draft threshold to CEX activity;
- automatically reject a customer or make a final legal determination;
- claim production or regulatory compliance.

## Next implementation milestones

1. Add automated lifecycle/event handling and state transition safeguards.
2. Add a staff-only Travel Rule review queue in React.
3. Add a controlled case-creation flow using an existing transaction.
4. Add a server-side wallet challenge and signature-verification sandbox.
5. Add synthetic scenario tests and measurable AML/Travel Rule evaluation.
