# Karobar360 Product Roadmap

Karobar360 is an offline-first local business product for desktop and mobile. The app must remain useful without accounts, internet, hosted services or background network work. Existing Drift/SQLite workflows and records take priority over new capabilities.

## Current foundation

- Flutter/Riverpod client with local Drift/SQLite persistence.
- Local product, inventory, purchase, sales, customer/supplier, khata, payment, cashbook, expense and returns workflows.
- Exact paisa arithmetic, double-entry journals, idempotency, audit events, transaction rollback and reconciliation.
- No remote authentication, API, server, sync queue or account prerequisite.

## Phase A — Reliable offline commercial MVP

1. **Protect and recover user data:** documented portable exports, encrypted user-controlled backups, restore drills, migration safety and clear recovery guidance.
2. **Finish local workflows:** reporting/daily close, numbering and printable documents, accessible onboarding, dependable search and error recovery.
3. **Localization and device quality:** Urdu/English flows and RTL, practical Roman Urdu support, Windows/Android/iOS target-device QA and offline Web checks where supported.
4. **Commercial readiness:** privacy/security review for on-device records, support and incident procedures, signed desktop/mobile releases, dependable update and rollback process.

## Later, only if locally useful

- Barcode lookup with manual fallback.
- User-initiated share-sheet documents; external messaging or payment integrations are not core dependencies.
- Multi-location workflows with explicit stock movement and reconciliation rules.
- OCR/voice/analytics only as optional, transparent local capabilities with real data sources and human confirmation. No fabricated metrics or automatic financial postings.

## Prioritization rules

- No network requirement for core operations and no automatic transfer of customer/business data.
- Preserve existing records, additive schema history and accounting invariants.
- Every posting is durable locally before success is shown; errors remain explicit.
- Reports derive only from actual local records. No sample transactions, simulated sign-in, pretend synchronization or invented analytics.
- Backups are not considered complete until a restore is demonstrated.
