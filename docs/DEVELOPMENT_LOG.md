# Development Log

## 2026-12-06 — Phase 01 foundation

- Created Flutter frontend and generated Windows, Android, iOS and Web platform runners.
- Replaced the starter counter demo with a responsive bilingual application shell and honest empty states.
- Added localization, theme, app configuration and future database/security/backup/sync boundaries.
- Preserved the full supplied SRS and documented planned modules, architecture, database/API/accounting proposals and security/recovery policy.
- Added root ignore rules and placeholder-only environment configuration.
- Verification: Flutter analyze passed; two Flutter widget tests passed; Web debug and Android debug builds passed. Windows C++ toolchain is missing; iOS build requires macOS/Xcode. See `DEVELOPMENT_STATUS.md` for limitations.

## 2026-12-07 — Phase 02, FR-03 product management

- Implemented Riverpod providers and Drift SQLite schema/repository for product and per-product selling unit data.
- Implemented product CRUD, search, active/inactive views, integer money/quantity parsing, product-level conversion validation, opening stock and threshold warnings.
- Preserved created timestamps during edits and prevented silent opening-stock changes.
- Added in-memory repository tests for persistence, conversions, duplicate codes, immutable opening stock, and exact scaled decimal parsing.
- Verification: Drift code generation completed; `flutter analyze` passed with no issues; `flutter test` passed all 11 tests; `flutter build web --debug` passed.

## Phase 03 — FR-05, FR-07 and FR-08

- Added additive Drift schema v2 tables for suppliers, shops/customers and immutable customer price versions. Existing v1 product tables are untouched by migration.
- Added persistent supplier and customer repositories with validation, timestamp-preserving edits, profile streams and no opening/current balance fields.
- Added customer product/base-unit/unit/category rate history, exact integer price resolution, default fallback, minimum-price warning and immutable quote snapshots.
- Foreign keys restrict customer/product deletion while historical price versions reference them. UI uses active/inactive status instead of delete actions.
- Added supplier and shop navigation, bilingual forms/profiles, search and status filtering; existing product navigation remains intact.
- Verification: 23 Flutter tests pass; analyzer and formatter pass. See `SRS_COVERAGE.md` for exact requirement boundaries and deferred accounting/sales dependencies.
