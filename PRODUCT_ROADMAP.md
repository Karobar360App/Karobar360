# Karobar360 Product Roadmap

This roadmap sequences commercial readiness around correctness and recoverability. It is directional; a phase is complete only when its release gates in `RELEASE_PLAN.md` pass. No dates are promises.

## Current foundation

- Flutter/Riverpod client and Drift/SQLite migrations.
- Local FR-03–FR-16 product, inventory, purchase, sales, party, khata and cashbook workflows.
- Exact paisa arithmetic, double-entry journals, idempotency, audit events, rollback/reversal rules and reconciliation tests.
- Local financial commands remain `pending_server_validation`. A single-device offline app is not yet a multi-tenant commercial service.

## Phase A — Reliable commercial MVP (next)

1. **Security and service foundation:** threat model, real registration/sign-in, tenant membership and server-side role checks, tenant-isolated API/database, device/session revocation, secrets management and privacy/data terms.
2. **Authoritative accounting sync:** API and PostgreSQL modular monolith; idempotent validation/posting, command acknowledgements, conflict review, safe retries, audit identity and server/client reconciliation. Preserve local-first use and existing SQLite records.
3. **Operations and recovery:** encrypted backups with separately controlled keys; automated restore drills; export/retention/deletion policy; monitoring, incident response and support runbooks. No production onboarding before recoverability is demonstrated.
4. **Core commercial usability:** tenant-scoped business branding, stable Urdu/English/Roman Urdu localization, document numbering/printing, accessible onboarding and support diagnostics.
5. **Release hardening:** migration and tenant-isolation suites, device/browser QA, performance, security review, privacy review, CI and signed release process. Subscription entitlements may be modeled but remain inactive.

## Phase B — Adoption and integrations

- Barcode-assisted product lookup with manual fallback.
- User-initiated WhatsApp/share-sheet documents, then a provider integration only after consent, authentication, delivery-state and cost controls are verified.
- Payment initiation/reconciliation with signed idempotent callbacks only after a provider and legal/security review.
- Optional digital storefront: tenant-approved catalog first; web orders remain drafts until the same authoritative stock/accounting posting rules accept them.
- Multi-branch locations with explicit branch permissions, linked stock transfers and branch/consolidated reconciliation.
- Additional currency, locale, tax and calendar support with documented per-market accounting rules.

## Phase C — Assisted intelligence

- Paper-register OCR that produces provenance-bearing, confidence-labeled drafts for human correction.
- Urdu, Roman Urdu and English voice entry that produces reviewed form suggestions.
- Recovery intelligence based on real invoice aging and consented reminders.
- Cash-flow forecasting based on reconciled records and explicit assumptions.
- Explainable business health indicators with versioned formulas, coverage and uncertainty.
- AI Business Advisor only with tenant opt-in, approved data-processing terms, source attribution, measurable quality, cost controls and human confirmation. Advice never posts transactions.

## Phase D — Commercial scaling

- Optional subscription entitlements and billing after product-market, support, compliance, tax and cancellation decisions are approved. Do not enable paid services as part of technical readiness.
- Scale, localization, enterprise identity, retention and regional hosting only in response to validated customer needs and an operations/security review.

## Prioritization rules

- Protect existing records, schema history and accounting invariants before feature breadth.
- Ship only capabilities with real data sources, explicit states and repeatable tests. No fabricated analytics, pretend AI, sample financial transactions or simulated sign-in.
- Distinguish local provisional state from server-validated posting in every UI, report and export.
- Gate any third-party transfer of personal or financial data behind opt-in and documented retention/security review.
- Reassess sequencing through user research with Pakistani wholesale traders; do not infer demand from fabricated usage metrics.
