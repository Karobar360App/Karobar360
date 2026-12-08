# SRS Coverage — Current Delivery

Updated 2026-12-09 for SRS v3.0. This matrix distinguishes local offline posting from authoritative backend validation.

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
| FR-11 Sales invoices | One invoice per posted delivery, exact rates/discounts, cash, advance application, udhaar, later receipts, outstanding balance and cost snapshot | Local sales invoice and customer ledger implemented. Direct-sale workflow remains future work; later receipts are now FIFO-allocated to invoices under FR-12. |
| FR-12 Customer Payments / Khata | Cash, bank, cheque, JazzCash and Easypaisa collections; partial/instalment collections; old udhaar recovery; overpayment to separate customer advances; reasoned opening receivable; allocations across invoices; chronological customer ledger with date filters | Implemented locally using exact paisa, receipt allocation rows (FIFO), atomic balanced journals and customer subledger. Every posted row is `pending_server_validation`; server-authoritative allocation and sync are pending. |
| FR-13 Supplier Payments / Advances | Cash/bank/cheque/wallet payments; partial settlement; multiple receipt allocation; opening payable; excess supplier advance; separate payable and advance ledgers; supplier history | Implemented locally using FIFO receipt allocations, exact-paisa journals, reversal correction and reconciliation. Purchase receipts can continue applying supplier advances. Backend validation remains pending. |
| FR-14 Cashbook / Financial Accounts | Named cash/bank/cheque/JazzCash/Easypaisa accounts; journal-derived balances; audited account opening; transfers; transaction history; transfers excluded from income/expense | Implemented locally. Balances are derived from journal lines; transfer postings touch only asset accounts. No editable balance fields or sample transactions are created. |
| FR-15 Expense Management | Category, amount, account, reference/notes; exact-paisa posting; cashbook reduction; audit and reversal corrections | Implemented locally with balanced expense/account journals, idempotency, rollback and pending server validation. |
| BR-01 Double entry | Purchases, opening stock, supplier activity, sales deliveries/COGS, customer and supplier advances/payments, account transfers, expenses, stock adjustments and purchase/sales returns write balanced journals | Local journal engine enforces balance and control-account/inventory reconciliation. Server-side posting/validation is not present. |
| BR-03 Supplier advances | Supplier advances are a separate asset ledger from payables; application is separately posted | Implemented locally; account posting and supplier control-account reconciliation are tested. |
| BR-05 Weighted average | Product base-unit stock value and quantity derive a moving average; receipt cost includes freight and discounts; historical receipt rates/costs are snapshots | Implemented with scaled integers and audited movements. No batch/warehouse costing. |
| BR-07 Audit/reversals | Append-only audit and stock/journal movements; receipt reversal writes offset events and requires reason; later stock events block stale reversals | Implemented locally. Actor identity and authorization await auth/backend. |
| BR-08 Atomicity/idempotency | Source, receipt lines, supplier ledger, stock movements, journal, audit and idempotency rows commit in a Drift transaction; injected failure proves rollback | Implemented and integration-tested with SQLite. |
| BR-09 Duplicate financial posting | Unique idempotency key and source constraints; retry returns original result; key reuse with changed data fails | Implemented and tested locally; cross-device uniqueness requires server. |
| BR-10 Money | PKR is integer paisa; quantity and unit conversion are 1e-6; WAC uses micro-paisa precision and integer/BigInt rounding | Implemented; no floating-point financial operations. |
| FR-16 Sales returns | Original invoice linkage, proportional historical selling rate/discount, returned-quantity cap, physical goods acceptance, cash refund or customer credit, original cost snapshot | Locally implemented. Later collections are FIFO allocated to invoices; cash refunds remain limited to direct cash received on the original invoice. |
| Sales and supplier settlement accounting | Separate receivable/payable and customer/supplier advance subledgers; invoice/receipt allocations; cash, bank, cheque and wallet accounts; reasoned opening balances; neutral account transfers; category expenses | Implemented locally with balanced journals, FIFO allocations, audit, reversals, rollback, idempotency and control-subledger reconciliation. Offline authoritative validation remains pending. |
| Database migration | v1→v3 preserves rows and seeds legacy opening stock once; v3→v4 adds purchase return cash-refund metadata; v4→v5 adds sales tables; v5→v6 adds financial accounts, entries and allocations | Additive and migration-tested; v5 customer, supplier, product and ledger records survive. Foreign keys restrict deletion of referenced records. |
| Offline validation | Every local purchase/stock/sales posting exposes `pending_server_validation` | Explicitly pending because FastAPI/PostgreSQL validation/sync is not implemented. |
| Localization | English/Urdu labels; active app locale drives RTL; sales, purchase, stock, master-data and payments/khata/cashbook/expense screens are integrated into navigation | Widget-tested. Urdu font shaping and device-level localization still require target-device QA. |

## Karobar360 SRS v3.0 commercial requirements

| Requirement | Current implementation/evidence | Status |
|---|---|---|
| FR-22 Registration, identity and tenant isolation | No backend/auth service; existing local postings remain pending server validation | NOT IMPLEMENTED; required before hosted commercial MVP |
| FR-23 Personalized business branding | No tenant-scoped branding settings or logo pipeline | NOT IMPLEMENTED |
| FR-24 Urdu, Roman Urdu, English and international localization | Existing English/Urdu locale and RTL behavior are retained; Roman Urdu workflow and tenant currency/timezone/date configuration are absent | PARTIAL; target-device QA required |
| FR-25 AI Business Advisor | No model/provider or AI claim is configured | NOT IMPLEMENTED; opt-in, provenance and human review required |
| FR-26 Voice entry | No speech capture/transcription | NOT IMPLEMENTED |
| FR-27 Paper register OCR | No OCR provider or extraction workflow | NOT IMPLEMENTED |
| FR-28 Explainable health score | No health score or fabricated analytics | NOT IMPLEMENTED |
| FR-29 Recovery intelligence | Receivable/payment history exists; ranked recovery recommendations and reminders are absent | NOT IMPLEMENTED |
| FR-30 Cash-flow forecasting | Actual ledger sources exist; no forecast is generated | NOT IMPLEMENTED |
| FR-31 Barcode scanning | No scanner integration | NOT IMPLEMENTED |
| FR-32 WhatsApp sharing | No WhatsApp provider or confirmed-send behavior is implemented | NOT IMPLEMENTED; user initiated only when added |
| FR-33 Payment integration | Local cash/bank/cheque/wallet method recording exists; no external gateway | NOT IMPLEMENTED as provider integration |
| FR-34 Digital storefront | No public catalog/storefront | NOT IMPLEMENTED |
| FR-35 Multi-branch | Current records are single-location; no branch dimension or transfer workflow | NOT IMPLEMENTED |
| FR-36 Subscription readiness | No billing/entitlement system; no paid service activated | ARCHITECTURE REQUIREMENT ONLY |
| Commercial CI and GitHub | Local workflow added; no configured private remote, branch protection or GitHub run | LOCAL CONFIGURATION ONLY; remote execution BLOCKED |

## Verification addendum

- Existing local application evidence remains as recorded above (57 test PASS, one browser smoke test skipped in native run; Web/Android debug builds PASS in the preceding phase).
- Commercialization documentation and workflow are not a release. They do not represent newly tested tenant, identity, AI, integration or hosted capabilities.
- Fresh regression after the Karobar360 display-name change: 57 tests PASS, one browser-only test skipped; formatter and analyzer PASS; Web debug and Android debug APK builds PASS. Drift file-backed tests emitted a debug warning about multiple `LocalDatabase` instances but passed.
- Maintained preview HTTP checks for index, JS, SQLite WASM and Drift worker: PASS (HTTP 200 each); served JS SHA-256 matched the newly built local bundle. Interactive Chrome runtime remains BLOCKED.
- Git diff whitespace check: PASS. Automated YAML parsing was unavailable (PyYAML absent), and no GitHub CI run is possible without the private remote.

## Integrity decisions

- Supplier and customer opening balances remain excluded from editable master records. Supplier opening balances require a future auditable opening journal; no amount is fabricated.
- Legacy product opening stock is migrated exactly once using the retained product purchase price as the best available valuation. The v1/v2 schema had no separate opening-cost history, so that valuation is explicitly recorded in the migration audit reason.
- Purchase-order quantities do not enter stock. Only posted actual receipt quantities create movements.
- Supplier advance balances and supplier payable balances are separate. A cash refund on a purchase return is posted to cash; a supplier credit reduces payable and cannot exceed it.
- A purchase return uses original receipt cost/rate snapshots for supplier settlement and current moving-average cost for inventory reduction; any difference is a purchase cost variance.
- Local transactions are queued-working records and are not represented as final until a future server acknowledges validation.

## Verification record

- Drift code generation: PASS, schema v6 output generated.
- Dart formatting: files were formatted; the CLI returned nonzero after formatting because host permissions denied updating the Dart telemetry session file.
- `flutter analyze`: PASS, no issues.
- `flutter test`: PASS, 57 passed; 1 browser-only smoke test skipped on native VM. All 48 baseline tests remain passing.
- Purchase/sales/inventory/financial database integration: PASS for file-backed financial persistence/reopen, v1 opening-stock preservation/one-time seed, v4→v5 and v5→v6 additive migrations, exact freight/rate/cost/money snapshots, partial receipt and delivery, WAC, customer/supplier advances, invoice/receipt allocation, opening balances, cashbook transfers, expenses, returns/refunds, duplicate prevention, balanced control-account reconciliation and injected atomic rollback.
- Flutter Web debug build: PASS. The maintained live preview serves `http://127.0.0.1:5500/frontend/build/web/`. HTTP resource availability is separately reported from interactive runtime.
- Android debug APK: PASS, rebuilt from the final tested sources.
- Maintained preview HTTP checks: PASS for the app index, rebuilt JavaScript bundle, SQLite WASM and Drift worker (HTTP 200). This confirms served resources only, not interactive browser execution.
- Actual Chrome runtime: BLOCKED. The Chrome-target smoke test launched the browser, reached `loading`, then stalled for over four minutes and was interrupted without a result. The live preview resources returned HTTP 200; this is availability evidence, not an interactive Chrome PASS.
- Windows debug build: BLOCKED based on the host's previously observed Developer Mode/symlink requirement; not retried. iOS build: BLOCKED because this host is Windows and lacks macOS/Xcode.
