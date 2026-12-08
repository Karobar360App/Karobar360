# Development Status

Updated 2026-12-07. Current delivery: FR-03 through FR-11 local product, party, pricing, inventory, purchase, sales order, delivery and invoicing workflows, including FR-16 sales returns.

## Implemented

- FR-03 Products remains in place with Riverpod, Drift, exact paisa and six-place quantities/units.
- FR-05 suppliers and FR-07 customer/shops retain their create/edit/view/search/status flows, profile fields, and customer credit limits. Opening/current balances remain outside master records.
- FR-08 customer product/unit and category rate versions retain history, resolve through exact override → product → category → default precedence, and preserve minimum-price warnings.
- Drift schema v5 has additive migrations. The v1→v3 upgrade preserves products/units and seeds legacy opening stock once into stock movement and balanced opening-equity journal records. The v3→v4 migration adds the purchase-return cash-refund flag, and v4→v5 adds sales tables without dropping records.
- New product opening stock writes its stock movement, opening-equity journal and audit row in the same SQLite transaction. Legacy opening valuation uses the retained purchase price as the migration valuation; the old schema did not preserve an opening-cost snapshot.
- Inventory summary derives live quantities and valuation from stock movements. Physical count reconciliation and damaged-stock adjustments require reasons; stock cannot be negative. Found stock on an empty balance requires an exact unit cost.
- Purchase orders store unit/rate snapshots and never increase stock. Partial actual receipts update received quantities and stock, including product-specific unit conversions, freight/loading capitalization, line/header discounts, cash/credit splits and applied supplier advances.
- Moving weighted-average cost retains six-place quantity precision and micro-paisa-per-base-unit cost precision. Receipt lines preserve their original unit factor, rate, discount, allocated freight and capitalized cost.
- Purchase returns use the original receipt rate for supplier credit/refund and current moving-average cost for inventory valuation. Refunds and supplier credits are distinct; credits cannot exceed payable. Later stock movements prevent a receipt reversal; eligible reversals write offset movements/journals and an audit reason.
- Supplier profiles show purchase history, payable/advance totals and ledger entries. Supplier advances, post-invoice payments, purchase payments and refunds have balanced journals and separate payable/advance treatment.
- Purchase receipt, return, stock adjustment, advance/payment posting uses Drift transactions, unique idempotency records, balanced journals, audit history and rollback on failure. Offline records are explicitly `pending_server_validation` until an authoritative backend exists.
- English/Urdu labels and RTL inheritance are retained. Purchases include order, receipt, return and status flows; stock destination keeps Products as its default tab and adds Stock summary/reconciliation.
- Foreign keys restrict deletion of records referenced by prices, purchase history, movements, journals and supplier ledger entries.
- FR-09 through FR-11 sales orders, deliveries and invoices use schema v5 tables, Riverpod and a transactional repository. Draft/confirmed/partially-delivered/delivered/cancelled states are supported. Orders and their advances do not touch stock or revenue; order cancellation is reasoned/audited and is blocked after delivery.
- Customer rates resolve through existing customer unit/product/category/default precedence and minimum-price warnings. The order form supports multiple products and product-specific mixed units; each order line retains the chosen rate and discount.
- Partial delivery posts a linked delivery challan and invoice, reduces stock, captures the current moving weighted-average COGS, and writes sales revenue, COGS, receivable and cash/advance settlement journals in one Drift transaction. Partial delivery is limited to unfulfilled order quantities and current inventory; negative stock and credit-limit breaches are rejected.
- Customer advances are separately journaled as liabilities and kept apart from receivables. Delivery applies available advances only to the invoice; later collections reduce receivables and any excess remains an advance. Customer profiles show order/invoice and ledger activity.
- FR-16 sales returns link to an original invoice and preserve invoice selling-price/discount and cost snapshots. Returns are capped by unreturned invoiced quantity. Physical acceptance controls stock re-entry; cash refunds and shop credits post separately.
- Sales order, delivery, payment and return posting use integer-paisa/BigInt calculations, idempotency keys, balanced journals, append-only movements, audit events and transaction rollback. File-backed sales persistence and ledger/inventory reconciliation are covered by tests. All local records remain `pending_server_validation`.

## Known boundaries

- There is no FastAPI/PostgreSQL backend, authorization, central validation, sync acknowledgement, multi-device stock reservation, or server audit identity. Local postings are working records, never authoritative server-validated transactions.
- The purchase form records actual goods receipt and invoice together. Separate receipt-before-invoice accrual workflow, tax, multi-warehouse stock, batches/expiry and transfer workflows are not implemented.
- Receipt UI currently enters one line at a time; repository commands support multiple product/unit lines and the database preserves snapshots.
- Supplier payments and advances are local cash-account postings; cash/bank account setup and reconciliation belong to FR-13/14 and are not implemented.
- PDF/thermal purchase documents, reporting/export and backup/restore remain FR-20/17/22 work.
- Later customer payments are recorded against aggregate receivables rather than allocated to individual invoices. Cash refunds are limited to cash received directly on the invoice; a later receipt cannot increase that invoice's refund allowance.
- Invoice corrections currently use linked returns. A separate sales invoice reversal, direct-sale workflow, server validation/sync acknowledgement, backend authorization, payment-account configuration, PDF/thermal challans, taxes, batch/warehouse tracking and reports remain future work.

## Verification

See [SRS_COVERAGE.md](SRS_COVERAGE.md) for the requirement matrix and final verification record:

- Drift `build_runner`: PASS, generated additive v5 schema.
- Dart formatting: source/test formatting ran successfully. The Dart command then returned nonzero because the host denied modification of `C:\Users\HP\AppData\Roaming\.dart-tool\dart-flutter-telemetry-session.json`; no security settings were changed.
- `flutter analyze`: PASS, no issues found.
- `flutter test`: PASS, 48 passed and 1 browser-only smoke test skipped on the native VM. The prior 37-test set and all 24 original tests remain passing.
- Native SQLite tests cover file-backed sales posting and reopen, v1 opening-stock and v4→v5 additive migrations, partial deliveries, mixed-unit customer rates, advances, payments, credit limits, returns, duplicate prevention, balanced journal/subledger/inventory reconciliation and atomic rollback.
- Android debug APK: PASS (`build/app/outputs/flutter-apk/app-debug.apk`). Flutter Web debug build: PASS (`build/web`, wasm dry run succeeded).
- Chrome runtime: BLOCKED. `flutter test --platform chrome test/web_runtime_test.dart` launched Chrome and reached the loading state but stalled for over four minutes without a test result, so the run was interrupted. The maintained preview serves `http://127.0.0.1:5500/frontend/build/web/`; `index.html`, JS, SQLite WASM and Drift worker returned HTTP 200. HTTP availability is not interactive runtime verification.
- Windows build: BLOCKED by the previously observed Developer Mode/symlink requirement; it was not retried. iOS build: BLOCKED on this Windows host; macOS/Xcode is required.
