# Architecture

> Commercial target: Karobar360. The existing Saeed Traders Flutter/Drift application is the offline client foundation. The architecture below describes both current boundaries and future hosted components; only items explicitly confirmed in `DEVELOPMENT_STATUS.md` are implemented.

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
- **Drift/SQLite:** installed and used for local product, inventory, purchasing, sales and financial records. Schema migrations are additive; money is integer paisa and quantity/conversion use six-place scaled integers. Web debug compilation passes. Browser interaction and target persistence still require verification.
- **GoRouter:** deferred; current shell navigation remains in place to preserve the established foundation behavior.
- **PostgreSQL/FastAPI:** central system design target; neither backend nor sync is implemented yet.

## Karobar360 tenant and service architecture (target)

The hosted product should begin as a modular monolith with explicit service modules for identity/tenancy, catalog, inventory, purchasing, sales, subledgers, journals, documents, synchronization and reporting. PostgreSQL is the authoritative store after server acceptance. Each business-owned record and background command is tenant-scoped; the server resolves tenant membership from the authenticated session, enforces role checks, and applies database constraints/policies in addition to application authorization. Never rely on a client-provided tenant identifier as authority.

Clients keep an encrypted or platform-protected local working copy and a durable command queue. Commands carry a stable operation ID, tenant/device context, expected version and dependencies. The server validates a command once, atomically posts source records, stock, subledgers, journals and audit events, and returns accepted/rejected/conflict state. Until that response, local financial activity remains visibly `pending_server_validation`. Retry is idempotent; financial conflicts require review. A plan/entitlement interface may gate future server capabilities, but no billing service or paid entitlement is configured.

Tenant logo/branding, locale, currency and branch settings are scoped to business identity. Branches add a second authorization and accounting dimension; inter-branch movements must be linked and reconciled. Future AI, OCR and voice adapters must be opt-in, disclose data flow and return provenance-bearing suggestions, never direct postings. External messaging/payment adapters require authenticated delivery/callback verification, idempotency and explicit consent.

## Security, backup and extension rules

- Identity, tenant authorization, subscription entitlement and posting authority belong to the server. There is no production auth implementation in the current client.
- Keep access tokens, provider credentials and encryption keys in approved platform/server secret stores, never ordinary app preferences or Git.
- Encrypt network traffic and server/backups at rest; separate backup encryption keys from backup files. Restore tests and data portability are release gates.
- Keep AI, OCR, speech, barcode, WhatsApp, payment and storefront providers behind typed interfaces so unavailable services fail visibly without fabricating results.
- Schema evolution stays additive and tested against real prior schema versions. Preserve stable identifiers and financial history during tenant assignment, import and branch migration.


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
