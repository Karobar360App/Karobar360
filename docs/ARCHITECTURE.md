# Architecture

## Scope of this phase

Phase 01 creates the Flutter app identity, responsive navigation shell, theme, English/Urdu labels and future-facing module boundaries. It does not implement financial transactions or business modules. Future module folders are organizational placeholders only.

## Proposed system shape

```text
Flutter clients (Windows / Android / iOS / Web)
  UI → state management → repositories
                  ↙               ↘
       platform local store       REST/JSON API
       SQLite on desktop/mobile           ↓
       IndexedDB-compatible Web     FastAPI modular monolith
                                            ↓
                                       PostgreSQL
```

- **Flutter** owns presentation, input and local pending-work indicators.
- **FastAPI** will own authentication, authorization, validation, financial posting and sync acceptance. A hidden or disabled UI control is never authorization.
- **PostgreSQL** is the central source of truth after server acknowledgement.
- **Local storage** is a working copy and offline command queue, not a second authority for posted financial records.
- **Documents** are generated from persisted transactions. Printing/reprinting never creates a financial posting.
- The initial backend should be a modular monolith, not microservices, so stock, subledger and journal changes can commit atomically.

## Flutter structure

```text
frontend/lib/
  app/                 app bootstrap and responsive shell
  core/config/         business defaults and environment configuration
  core/localization/   Urdu/English strings and locale behavior
  core/theme/          shared design tokens and theme
  core/database/       future storage boundary
  core/accounting/     future accounting domain boundary
  core/security/       future secure storage/auth boundary
  core/backup/         future backup boundary
  core/sync/           future synchronization boundary
  shared/widgets/      reusable UI components
  features/            planned feature-first modules
```

The shell uses Flutter Material 3 and built-in localization support. It switches navigation between a drawer on narrow screens and a navigation rail on wider screens. Theme colors are deep forest green and warm white. Urdu layout direction follows the active locale. No financial data is mocked into the interface.

### Dependency decisions

- **Riverpod:** installed and used for locale, database, repository and product-list state.
- **Drift/SQLite:** installed and used for local products and per-product selling units. The generated schema uses migrations; money is stored as integer paisa and quantity/conversion as six-place scaled integers. Web debug compilation passes. Browser runtime persistence still requires testing on deployment targets.
- **GoRouter:** deferred; current shell navigation remains in place to preserve the established foundation behavior.
- **PostgreSQL/FastAPI:** central system design target; neither backend nor sync is implemented yet.


## Data and transaction boundaries

Every financial posting should be one backend database transaction that writes the source document, ledger effects, stock effects, balanced journal, audit event and idempotency result. A failure rolls all of them back. Posted rows are immutable. Corrections are linked reversals/adjustments.

Use UUIDs for stable cross-device identity. Use server-generated human document numbers; offline clients may show a provisional reference. Use decimal database columns and preserve the exact historical unit conversion, price, discount and cost snapshots on posted lines.

## Offline policy

Offline actions are queued as immutable client commands with a client UUID, device ID, creation time and dependencies. Until acknowledged by the server, the UI labels them pending/provisional. The API validates authorization, current versions, stock and business period. Retries are idempotent. Conflicts are visible and resolved through explicit authorized operations; there is no silent last-write-wins.

Disconnected devices cannot guarantee globally correct stock or balances simultaneously. If the business needs offline deliveries to be final on multiple disconnected devices, a stock allocation/reconciliation policy must be approved first.

## API and persistence proposal

Use `/api/v1` REST endpoints grouped by auth/devices, business settings, products/units, customers, suppliers, prices, orders, receipts/deliveries, invoices/returns, payments/allocations, accounts/transfers, expenses, reports, documents and synchronization. Posting endpoints require an idempotency key and expected version, enforce server-side permission, and return 409 for stale conflicting state.

PostgreSQL should normalize users/roles, products/units, customers/suppliers, order and receipt lines, invoices, payments/allocations, accounts, journal entries/lines, stock movements and audit/sync records. Enforce foreign keys and unique business-scoped document numbers. Treat journal and stock movements as append-only. Balances may be cached only as rebuildable projections.

## Platform limitations

- iOS compilation, signing and release verification require macOS with Xcode; this Windows environment can only generate the iOS project files.
- Windows builds require Flutter's supported Visual Studio C++ workload and Windows SDK.
- Android builds require Android SDK components and a compatible JDK.
- Web offline storage and thermal/direct printing vary by browser and require target-device testing.
- Urdu glyph shaping depends on available fonts; verify on real Windows, Android, iOS and browser devices before release.

## Phase 02 — FR-03 product management

- Added Riverpod dependency injection and live product state with Drift SQLite persistence.
- Product records store exact money as integer paisa and quantities/conversions as scaled integers. Product-specific unit factors are retained with the product.
- Added bilingual product list and form into the existing Stock destination, with search, active/inactive filtering, low-stock and minimum-price warnings.
- Opening stock cannot be changed through an edit because stock changes must later be represented by auditable FR-04 movements. Initial product opening stock remains editable only at creation.
- No other navigation destination or dashboard behavior was changed. The database is local only and is not yet synchronized with a backend.

## Phase 03 — local master data and pricing

The local Drift schema now includes supplier and customer/shop master records, customer-specific price history and category price history. The v1→v2 migration is additive. Riverpod repository/stream providers power the list and profile screens. Supplier/customer balances remain outside the master records pending the auditable accounting workflow. Customer rate resolution is deterministic and produces an immutable quote snapshot; sales/purchase modules remain unimplemented.
