# Karobar360 Release Plan

Karobar360 is an offline-first desktop/mobile product. Builds from this checkout are engineering artifacts, not production releases. No server, online account or remote sync is required or included.

## Release channels

1. **Engineering builds:** source validation and local synthetic test data only.
2. **Internal validation:** verify local workflows on supported devices without importing production records into test systems.
3. **Invited pilot:** only after backup/restore, data portability, support and privacy gates pass.
4. **General availability:** after pilot findings, signed release review, device QA and approved user-facing policies.

## Commercial MVP gates

- [ ] Formatting, analysis, unit/widget/database/migration tests and required platform builds pass in CI.
- [ ] Products, customers, sales, purchases, khata, stock, payments and reports work without internet or account setup.
- [ ] Existing SQLite users upgrade without data loss; export and encrypted backup/restore have been demonstrated.
- [ ] Local financial postings preserve exact-money, double-entry, idempotency, append-only audit and reconciliation invariants.
- [ ] Urdu/English and RTL workflows pass desktop/mobile interaction and accessibility QA.
- [ ] Privacy notice, local data protection guidance, support, update/rollback and recovery procedures are approved.
- [ ] No credential, customer record, database, export, backup archive, signing key or build output is included in source or public artifacts.

## Per-release procedure

1. Review scoped changes and migration notes. Keep private user data and local database files out of staged changes.
2. Run formatter, analyzer, automated tests, persistence/migration/reconciliation checks, and builds on capable runners.
3. Verify offline startup and core workflows on target platforms; document unsupported capabilities honestly.
4. Review dependencies, security, localization, export and recovery behavior.
5. Tag only a reviewed commit with green CI. Sign and restrict release artifacts.
6. Pilot with user consent and a verified exit/export path; monitor support issues and retain a tested rollback route.

## Current blockers

- Encrypted backup, export and demonstrated restore are not complete.
- Production-target desktop/mobile interaction QA and signed release process remain outstanding.
- Data-protection, retention, support and recovery policies require product-owner approval.
