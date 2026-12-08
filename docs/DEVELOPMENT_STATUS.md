# Development Status

Updated 2026-12-09. Current delivery: FR-03 through FR-16 local product, party, pricing, inventory, purchase, sales, payment, khata, cashbook, expense and returns workflows.

Before this phase, the source tree was backed up to `backups/source-baseline-pre-fr12-20261209.zip` and the reviewed local-only Git baseline was committed as `4f63a30`. No external remote or push was used. The baseline excluded local databases, credentials, backups and build output.

## Implemented

- FR-03 Products remains in place with Riverpod, Drift, exact paisa and six-place quantities/units.
- FR-05 suppliers and FR-07 customer/shops retain their create/edit/view/search/status flows, profile fields, and customer credit limits. Opening/current balances remain outside master records.
- FR-08 customer product/unit and category rate versions retain history, resolve through exact override → product → category → default precedence, and preserve minimum-price warnings.
- Drift schema v6 has additive migrations. The v1→v3 upgrade preserves products/units and seeds legacy opening stock once into stock movement and balanced opening-equity journal records. The v3→v4 migration adds the purchase-return cash-refund flag, v4→v5 adds sales tables, and v5→v6 adds financial accounts/entries/payment allocations without dropping records.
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
- FR-12 customer collections and FR-13 supplier payments support cash, bank, cheque, JazzCash and Easypaisa methods, partial installments, udhaar recovery, down payments, overpayments as separate advances, and FIFO allocations across open invoices/receipts. Outstanding opening balances are settled through the party control ledger when no old invoice document exists. Receipt/invoice returns are accounted for when calculating remaining document balances.
- Customer and supplier opening receivables/payables use reasoned, idempotent opening journals against Opening Equity. Opening cash/bank amounts use reasoned journals against Opening Equity; no balance is directly editable on a party or account record.
- FR-14 named financial accounts keep no stored balance totals; cashbook balances derive from journals, including migrated legacy `cash` entries. Transfers debit one account and credit another without income/expense posting. Payment account, reference, method and notes are retained.
- FR-15 category expenses post balanced expense/account journals. Customer/supplier payments, opening balances, transfers, expenses and corrections store immutable `pending_server_validation` financial entries, idempotency records and audit events in one SQLite transaction. Corrections reverse linked journals and party-ledger deltas; injected failure tests confirm rollback.
- The Khata view merges customer or supplier ledger sources chronologically, shows running balances and supports start/end date filters. Payment history retains method, reference, notes, applied amount and unapplied advance. Cashbook displays each current journal-derived account balance; account transfer and expense forms are integrated under Payments navigation.
- The system reconciliation check validates every journal, inventory value against stock movements, and receivable/payable/advance control accounts against party subledgers. Test coverage includes FIFO payments across multiple supplier receipts and file-backed financial data after close/reopen.

## Known boundaries

- There is no FastAPI/PostgreSQL backend, authorization, central validation, sync acknowledgement, multi-device stock reservation, or server audit identity. Local postings are working records, never authoritative server-validated transactions.
- The purchase form records actual goods receipt and invoice together. Separate receipt-before-invoice accrual workflow, tax, multi-warehouse stock, batches/expiry and transfer workflows are not implemented.
- Receipt UI currently enters one line at a time; repository commands support multiple product/unit lines and the database preserves snapshots.
- Individual invoice allocation is currently FIFO. User-directed allocation selection and central server allocation policy remain future work. Financial-account cashbook history is available from journal/entry records; export and formal bank statement reconciliation remain future work.
- PDF/thermal purchase documents, reporting/export and backup/restore remain FR-20/17/22 work.
- Sales-return cash refunds remain capped at cash received directly against that invoice, preserving the existing tested rule. A later customer receipt does not increase its refund allowance.
- Invoice corrections currently use linked returns. A separate sales invoice reversal, direct-sale workflow, server validation/sync acknowledgement, backend authorization, payment-account configuration, PDF/thermal challans, taxes, batch/warehouse tracking and reports remain future work.

## Verification

See [SRS_COVERAGE.md](SRS_COVERAGE.md) for the requirement matrix and final verification record:

- Drift `build_runner`: PASS, generated additive v6 schema.
- Dart formatting: source/test formatting ran successfully. The Dart command then returned nonzero because the host denied modification of `C:\Users\HP\AppData\Roaming\.dart-tool\dart-flutter-telemetry-session.json`; no security settings were changed.
- `flutter analyze`: PASS, no issues found.
- `flutter test`: PASS, 57 passed and 1 browser-only smoke test skipped on the native VM. All 48 tests present at the start of this phase remain passing.
- Native SQLite tests cover file-backed sales and financial posting/reopen, v1 opening-stock and v4→v5/v5→v6 additive migrations, partial deliveries, mixed-unit customer rates, supplier receipt allocations, advances, payments, credit limits, returns, duplicate prevention, balanced journal/subledger/inventory reconciliation and atomic rollback.
- Android debug APK: PASS, rebuilt from final tested sources at `build/app/outputs/flutter-apk/app-debug.apk`. Flutter Web debug build: PASS, rebuilt from final tested sources at `build/web`; wasm dry run succeeded.
- Maintained preview HTTP: PASS at `http://127.0.0.1:5500/frontend/build/web/`. The index, current JS bundle, SQLite WASM and Drift worker each returned HTTP 200. This confirms HTTP availability only; interactive browser execution was not re-run in this phase. The last recorded Chrome test attempt remains BLOCKED after launching Chrome and stalling at loading.
- Chrome runtime: BLOCKED. `flutter test --platform chrome test/web_runtime_test.dart` launched Chrome and reached the loading state but stalled for over four minutes without a test result, so the run was interrupted. The maintained preview serves `http://127.0.0.1:5500/frontend/build/web/`; `index.html`, JS, SQLite WASM and Drift worker returned HTTP 200. HTTP availability is not interactive runtime verification.
- Windows build: BLOCKED by the previously observed Developer Mode/symlink requirement; it was not retried. iOS build: BLOCKED on this Windows host; macOS/Xcode is required.

## Karobar360 commercial expansion (2026-12-09)

- Product identity and requirements updated to Karobar360 SRS v3.0. Saeed Traders remains the initial business context; local FR-03–FR-16 behavior and database records are preserved.
- Added root-level product roadmap, commercial strategy and release plan, plus a read-only-permissions Flutter CI workflow for formatting, Drift generation verification, analysis, tests, Web debug build and Android debug APK.
- Documentation separates currently delivered local features from planned commercial platform capabilities. No authentication, tenant service, AI, OCR, voice, payment, WhatsApp API, storefront, managed backup or subscription billing is claimed or configured.
- Fresh local verification after the Karobar360 title change: full `flutter test` PASS (57 passed, 1 browser-only test skipped), `dart format --output=none --set-exit-if-changed lib test` PASS (36 files, none changed), `flutter analyze` PASS (no issues), `flutter build web --debug` PASS and `flutter build apk --debug` PASS.
- Drift tests emit the existing debug warning when multiple `LocalDatabase` instances reuse a query executor in file-backed tests; this run still passed. No database data was changed by the documentation work.
- CI workflow syntax was manually reviewed. Automated YAML parsing was unavailable because PyYAML is not installed; the workflow itself has not run on GitHub.
- Maintained preview HTTP check: PASS, index, current JS bundle, SQLite WASM and Drift worker each returned HTTP 200. The served JS SHA-256 matched the newly built local bundle and contained `Karobar360`. Interactive Chrome runtime remains BLOCKED as recorded above.
- Git evidence: local reviewed baseline `4f63a30`; no remote configured and connected GitHub repository access exposes no Karobar360/Saeed Traders private repository. No push was made. A private remote and actual GitHub CI execution remain BLOCKED pending repository access/creation.
- Commercial MVP remains BLOCKED on production identity and tenant isolation, authoritative sync/posting, encrypted recoverable backups, operational/legal review, and verified interactive Chrome runtime. See [RELEASE_PLAN.md](../RELEASE_PLAN.md).
