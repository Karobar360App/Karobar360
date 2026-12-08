# Accounting Rules and Local Transaction Posting

**Status (2026-12-09):** FR-03 through FR-16 local workflows include purchase, inventory, sales, customer/supplier settlement, cashbook and expenses. Central authority, user permissions and accountant approval are pending.

## Invariants

- Each journal balances in integer paisa. Financial code does not use binary floating point.
- Supplier advances are assets separate from payables. Payments settle supplier balances first; excess is recorded as an advance. Customer advances are liabilities separate from receivables; excess collections remain advances, never sales income.
- Purchase orders are operational intent and never affect stock or journals.
- Only goods physically received post stock. Receipt, stock movement, supplier subledger, journal, audit event and idempotency result commit in one Drift/SQLite transaction.
- Every locally posted purchase/stock record is marked `pending_server_validation`. Local SQLite checks do not substitute for future FastAPI/PostgreSQL validation.
- Stock/journal movements and receipt/return source snapshots are append-only. Corrections use an offset/reversal with a reason and original reference. Stale receipt reversals are rejected if later stock movements exist.
- Negative stock is rejected. Adjustments/damage require an explanatory reason.
- A draft or confirmed order is not a sale and has no stock or revenue effect. An order advance is a customer liability until applied to a posted invoice.
- Delivery, invoice, stock movement, inventory/COGS, receivable and any delivery settlement post atomically. Quantities delivered cannot exceed order balances.
- Historical invoice selling rates, discounts, conversion factors and WAC cost snapshots are immutable. A later rate or cost change cannot rewrite an invoice.
- A sales return must reference the original invoice and cannot exceed unreturned invoiced quantity. Stock is added only when goods are explicitly accepted.
- Opening customer receivables, supplier payables and financial-account amounts use reasoned opening entries against Opening Equity. Master records do not expose editable balances.
- Customer and supplier payments allocate oldest open invoices/receipts first. Balances that have no invoice/receipt reference (including verified opening udhaar) are settled against the party subledger; remaining cash is an advance.
- Cash, bank, cheque, JazzCash and Easypaisa activity uses named accounts and integer-paisa journals. Account balances derive from journal lines, never stored editable totals.
- Transfers debit one financial account and credit another. They do not post income or expense. Recovery of old udhaar debits cash and credits receivables; it does not post sales revenue or profit.
- Expenses debit a named expense category and credit the selected financial account. Corrections create a linked reverse journal, subledger offsets where relevant, an audit reason and idempotency result. Source records are not deleted.
- Financial entries, payment allocations, journals, party-ledger rows, idempotency and audit events are committed in the same SQLite transaction. Local entries stay `pending_server_validation` until backend acknowledgement.

## Implemented purchase journals

| Event | Debit | Credit |
|---|---|---|
| Goods receipt with supplier invoice | Inventory (net line value less discounts plus allocated freight/loading) | Cash paid + supplier advances applied + remaining supplier payable |
| Supplier advance | Supplier Advances | Cash |
| Supplier payment against payable | Supplier Payables | Cash |
| Supplier advance applied to a purchase | Supplier Payables is reduced on purchase posting | Supplier Advances is reduced on purchase posting |
| Purchase return for supplier credit | Supplier Payables | Inventory at current WAC; purchase cost variance for difference |
| Purchase return with cash refund | Cash | Inventory at current WAC; purchase cost variance for difference |
| Stock found/adjusted upward | Inventory | Stock Adjustment |
| Stock reduced/damaged | Stock Adjustment or Inventory Loss | Inventory |
| Opening stock | Inventory | Opening Equity |

The old product schema had no opening-cost snapshot. Its one-time migration values existing opening quantity at its retained purchase price, then writes a migration audit record. Later product edits cannot modify that opening event.

## Implemented sales journals

| Event | Debit | Credit |
|---|---|---|
| Draft or confirmed order with cash advance | Cash | Customer Advances (liability) |
| Posted delivery / invoice | Accounts Receivable; COGS at captured WAC | Sales Revenue; Inventory at captured WAC |
| Cash or advance settled at delivery | Cash; Customer Advances (up to the available amount) | Accounts Receivable |
| Later customer payment | Cash | Accounts Receivable to the available outstanding amount; excess to Customer Advances |
| Credit return | Sales Returns | Accounts Receivable up to the outstanding amount; excess to Customer Advances |
| Cash refund return | Sales Returns | Cash |
| Physically accepted returned goods | Inventory at original invoice COGS snapshot | COGS |

Customer advances and receivables use separate customer-ledger columns and separate control accounts. Delivery and payment journals are balanced independently; customer ledger totals are checked against their general-ledger control-account totals. A customer payment in excess of the receivable remains an advance and is not revenue.

## Customer and supplier settlement, accounts and expenses

| Event | Debit | Credit |
|---|---|---|
| Customer payment to cash/bank/wallet | Selected financial account | Accounts Receivable up to the outstanding balance; Customer Advances for excess |
| Supplier payment from cash/bank/wallet | Supplier Payables up to the outstanding balance; Supplier Advances for excess | Selected financial account |
| Customer opening udhaar | Accounts Receivable | Opening Equity |
| Supplier opening payable | Opening Equity | Supplier Payables |
| Financial-account opening amount | Selected financial account | Opening Equity |
| Transfer between accounts | Destination financial account | Source financial account |
| Expense | Expense category | Selected financial account |
| Reversal/correction | Inverse of the source journal | Inverse of the source journal |

Invoice and receipt allocations are append-only references. FIFO is the current local default; all selected amounts remain bounded by the party's reconciled control balance. Returned invoice/receipt credits reduce the available document balance. Existing aggregate payments remain reconcilable without fabricating historic invoice allocations.

Sales return value uses the original invoice selling rate and allocated discount. Accepted goods return at the original invoice cost snapshot; unaccepted goods do not create a stock movement or reverse COGS. Cash refunds are capped at cash received directly against the invoice. Later customer collections are FIFO allocated to open invoices but do not increase that invoice's direct-cash refund allowance.

## Costing and exact values

- Product stock is converted to the product-specific base unit. Quantity uses a 1e-6 scale.
- Moving weighted-average rate is stored as micro-paisa per base unit. Cost extensions use integer/BigInt half-up rounding and a 1e12 scale for quantity × rate.
- Line and invoice discounts reduce inventory cost. Freight/loading is allocated across merchandise lines with integer remainders distributed so total capitalized cost equals the receipt total.
- Receipt lines retain unit name, conversion factor, ordered/received quantity, actual rate, discount, freight allocation and capitalized cost. Later purchase rates cannot rewrite them.
- Sales invoice lines retain unit, conversion factor, delivered quantity, price, discount, base quantity and cost snapshot. Partial deliveries create separate delivery challans/invoices and capture the then-current moving weighted-average cost.
- Purchase return settlement uses the original purchase line rate/cost. The returned inventory uses the current moving-average stock value; any difference is posted to Purchase Cost Variance.

## Remaining decisions and scope

Tax, financial-year and period locking, warehouse/batch/expiry policy, backdating, and authoritative central payment-allocation rules require accountant/business decisions. Separate goods receipt followed by a later supplier invoice is not implemented; the local purchase form posts actual receipt and invoice atomically. There is no FastAPI/PostgreSQL backend or synchronization acknowledgement yet: all local financial records remain visibly pending authoritative server validation. Sales invoice corrections are currently made through linked sales returns. Customer and supplier payments allocate FIFO in the local workflow; user-directed allocation editing and server-side allocation policies remain future work.
