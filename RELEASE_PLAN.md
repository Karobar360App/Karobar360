# Karobar360 Release Plan

Release status is evidence-based. Dates remain unset until owners and dependencies are agreed. Builds from this development checkout are not production releases.

## Release channels

1. **Engineering builds:** local or CI artifacts for developers; no real business data, secrets or production credentials.
2. **Internal validation:** controlled test business and synthetic fixtures explicitly labeled as tests; production exports and customer data are excluded.
3. **Invited pilot:** only after the commercial MVP gates below, with consent, support, recovery drills and an exit/export procedure.
4. **General availability:** only after pilot findings, legal/privacy review, security assessment, support readiness and signed platform releases.

## MVP release gates

- [ ] Private source repository and protected default branch; review-required changes and least-privilege CI token permissions.
- [ ] CI verified on the actual private GitHub repository for formatting, analysis, unit/widget/database/migration tests and required builds.
- [ ] Server-side authentication, verified account recovery, tenant isolation and authorization; adversarial cross-tenant tests pass.
- [ ] PostgreSQL/API posting and synchronization tests prove idempotency, atomic journals/stock/subledgers, rollback, reversal, conflict behavior and reconciliation.
- [ ] Existing SQLite users can upgrade without data loss; tested backup/restore, export and documented recovery objective.
- [ ] No unresolved critical/high security findings; secrets scanning and dependency review are active; operational logging excludes sensitive financial data.
- [ ] Urdu/English/Roman Urdu core workflow and production-target device/browser interaction QA pass, including accessible error and pending-validation states.
- [ ] Privacy notice, terms, retention/deletion, incident, support, onboarding and release/rollback runbooks approved.
- [ ] Pilot acceptance criteria and migration/import reconciliation signed off by product and accounting owners.
- [ ] No paid service is activated by default; any future billing is separately approved and tested.

## Per-release procedure

1. Review scoped changes, SRS coverage and migration notes. Confirm no database, credentials, backup archive, private key or generated build is staged.
2. Run generated-code checks, formatter, analyzer, complete automated tests, file-backed persistence, migration and financial reconciliation tests.
3. Build each supported target on a capable runner. Record host/runtime limits; an HTTP 200 is not a browser interaction test.
4. Review dependency/security results, changelog, localization, data export and rollback steps.
5. Tag only a reviewed commit whose CI evidence is green. Keep build artifacts signed and access-restricted; retain no business database in public artifacts.
6. Deploy first to internal validation, check health and reconciliation, then use an explicit approval for pilot/production rollout. Monitor and retain a tested rollback route.

## Current evidence snapshot

As recorded in `docs/DEVELOPMENT_STATUS.md`, local verification reported 57 passing tests and one browser-only test skipped by the native suite. Flutter Web debug and Android debug APK builds passed in the preceding verified phase. The Chrome interaction test remained blocked after hanging; served preview resources returned HTTP 200, which is not runtime verification. This snapshot is not GitHub CI evidence and does not satisfy the MVP gates.

## Current release blockers

- No private Karobar360 GitHub remote is configured or visible through the connected repository access. No push is made to unrelated public repositories.
- No production backend, real authentication, tenant isolation, authoritative sync or server-side accounting validation exists.
- Encrypted managed backup/restore service, security review, support operations, legal/privacy approval and production device QA are not complete.
