# SRS Coverage — Current Delivery

Updated 2026-12-07 for SRS v2.0. This matrix distinguishes local offline posting from authoritative backend validation.

| SRS section | Delivered coverage | Status / remaining |
|---|---|---|
| FR-03 Products | Product data, integer-paisa prices, scaled quantities, per-product units, initial stock, minimum stock, search/status and warnings | Preserved; initial stock now creates an auditable movement/journal |
| FR-04 Inventory | Opening-stock migration, purchase receipts, returns, damaged goods, physical count adjustments, movement history, current quantity/value and low-stock indicators; negative stock rejected | Local implementation covered, including posted sales deliveries and physically accepted sales returns; stock transfers remain future work. Existing migration valuation uses purchase price because no historic opening cost was stored. |
| FR-05 Suppliers | Create/edit/profile/search/status; contact, phone, address, market and notes; history, payable, payment, advance and ledger views | Local master and purchase ledger implemented. Authenticated user identity and central balances await backend. |
| FR-06 Purchases | Orders, partial receiving, invoice number/history, mixed-unit repository postings, freight/loading, discounts, cash/credit, advances, supplier payments, purchase returns and cash refunds | Local transaction flow implemented. Current UI receives one product/unit line at a time. Invoice and goods receipt are posted together; receipt-before-invoice accrual is not implemented. |
| FR-07 Customers/Shops | Shop/contact/phone/address/market/notes, exact optional credit limit, create/edit/profile/search/status | Preserved. Customer khata, order/invoice history, collections, advances, balances and returns now use a real local ledger. |
| FR-08 Customer-specific pricing | Product/base/additional-unit and category versions, exact override/category/default precedence, minimum warning and snapshots | Preserved. Manual sale override permission requires future authentication/sales. |
| FR-09 Sales orders | Riverpod/Drift order form, customer rates, mixed product/unit lines, order/line discounts, captured rate and min-price warning; order statuses draft, confirmed, partially delivered, delivered and cancelled | Local order workflow is implemented. Orders do not touch stock or revenue. Cancel requires a reason and is blocked after any delivery. Drafts require confirmation before delivery. |
| FR-10 Delivery | Partial/multiple deliveries, remaining quantity enforcement, delivery person/notes and delivery challan number; atomic stock and invoice posting | Local delivery flow is implemented. No delivery-person assignment/route optimization or PDF challan yet. |
| FR-11 Sales invoices | One invoice per posted delivery, exact rates/discounts, cash, advance application, udhaar, later receipts, outstanding balance and cost snapshot | Local sales invoice and customer ledger implemented. Direct-sale workflow and invoice-level payment allocations are not yet implemented. |
| BR-01 Double entry | Purchases, opening stock, supplier activity, sales deliveries/COGS, customer advances/payments, stock adjustments and purchase/sales returns write balanced journals | Local journal engine enforces balance. Server-side posting/validation is not present. |
| BR-03 Supplier advances | Supplier advances are a separate asset ledger from payables; application is separately posted | Implemented locally; cash account configuration and reconciliation remain future work. |
| BR-05 Weighted average | Product base-unit stock value and quantity derive a moving average; receipt cost includes freight and discounts; historical receipt rates/costs are snapshots | Implemented with scaled integers and audited movements. No batch/warehouse costing. |
| BR-07 Audit/reversals | Append-only audit and stock/journal movements; receipt reversal writes offset events and requires reason; later stock events block stale reversals | Implemented locally. Actor identity and authorization await auth/backend. |
| BR-08 Atomicity/idempotency | Source, receipt lines, supplier ledger, stock movements, journal, audit and idempotency rows commit in a Drift transaction; injected failure proves rollback | Implemented and integration-tested with SQLite. |
| BR-09 Duplicate financial posting | Unique idempotency key and source constraints; retry returns original result; key reuse with changed data fails | Implemented and tested locally; cross-device uniqueness requires server. |
| BR-10 Money | PKR is integer paisa; quantity and unit conversion are 1e-6; WAC uses micro-paisa precision and integer/BigInt rounding | Implemented; no floating-point financial operations. |
| FR-16 Sales returns | Original invoice linkage, proportional historical selling rate/discount, returned-quantity cap, physical goods acceptance, cash refund or customer credit, original cost snapshot | Locally implemented. Later collected receipts are not allocated to individual invoices, so cash refund limit is direct invoice cash received. |
| Sales ledger/accounting | Separate customer receivable/advance subledgers; cash advance liability; balanced journals for invoices, COGS, cash/advance settlement, collections and returns | Local control-account reconciliation and balanced-journal checks implemented. Payment routing to configured bank/wallet accounts and invoice-level allocation await FR-12/14. |
| Database migration | v1→v3 preserves rows and seeds legacy opening stock once; v3→v4 adds purchase return cash-refund metadata; v4→v5 adds sales tables without dropping existing history | Additive and migration-tested; foreign keys restrict deleting referenced records. |
| Offline validation | Every local purchase/stock/sales posting exposes `pending_server_validation` | Explicitly pending because FastAPI/PostgreSQL validation/sync is not implemented. |
| Localization | English/Urdu labels; active app locale drives RTL; sales, purchase, stock and master-data pages are integrated into existing navigation | Widget-tested. Urdu font shaping and device-level localization still require target-device QA. |

## Integrity decisions

- Supplier and customer opening balances remain excluded from editable master records. Supplier opening balances require a future auditable opening journal; no amount is fabricated.
- Legacy product opening stock is migrated exactly once using the retained product purchase price as the best available valuation. The v1/v2 schema had no separate opening-cost history, so that valuation is explicitly recorded in the migration audit reason.
- Purchase-order quantities do not enter stock. Only posted actual receipt quantities create movements.
- Supplier advance balances and supplier payable balances are separate. A cash refund on a purchase return is posted to cash; a supplier credit reduces payable and cannot exceed it.
- A purchase return uses original receipt cost/rate snapshots for supplier settlement and current moving-average cost for inventory reduction; any difference is a purchase cost variance.
- Local transactions are queued-working records and are not represented as final until a future server acknowledges validation.

## Verification record

- Drift code generation: PASS, schema v5 output generated.
- Dart formatting: files were formatted; the CLI returned nonzero after formatting because host permissions denied updating the Dart telemetry session file.
- `flutter analyze`: PASS, no issues.
- `flutter test`: PASS, 48 passed; 1 browser-only smoke test skipped on native VM. This includes the previous 37-test suite and original 24 tests.
- Purchase/sales/inventory database integration: PASS for file-backed posting and reopen, v1 opening-stock preservation/one-time seed, v4→v5 additive migration, exact freight/rate/cost snapshots, no stock from orders, partial/mixed-unit deliveries, WAC, advances and payments, credit limits, balanced journal/subledger reconciliation, returns/refunds, duplicate prevention and atomic rollback.
- Flutter Web debug build: PASS. The maintained live preview serves `http://127.0.0.1:5500/frontend/build/web/`. HTTP resource availability is separately reported from interactive runtime.
- Android debug APK: PASS.
- Actual Chrome runtime: BLOCKED. The Chrome-target smoke test launched the browser, reached `loading`, then stalled for over four minutes and was interrupted without a result. The live preview resources returned HTTP 200; this is availability evidence, not an interactive Chrome PASS.
- Windows debug build: BLOCKED based on the host's previously observed Developer Mode/symlink requirement; not retried. iOS build: BLOCKED because this host is Windows and lacks macOS/Xcode.
