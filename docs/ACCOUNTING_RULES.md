# Accounting Rules and Local Transaction Posting

**Status:** Local purchase, inventory, sales, delivery, invoicing and return posting are implemented. Central authority, user permissions and accountant approval are pending.

## Invariants

- Each journal balances in integer paisa. Financial code does not use binary floating point.
- Supplier advances are assets separate from payables. A payment larger than payable is rejected; it must be recorded as an advance.
- Purchase orders are operational intent and never affect stock or journals.
- Only goods physically received post stock. Receipt, stock movement, supplier subledger, journal, audit event and idempotency result commit in one Drift/SQLite transaction.
- Every locally posted purchase/stock record is marked `pending_server_validation`. Local SQLite checks do not substitute for future FastAPI/PostgreSQL validation.
- Stock/journal movements and receipt/return source snapshots are append-only. Corrections use an offset/reversal with a reason and original reference. Stale receipt reversals are rejected if later stock movements exist.
- Negative stock is rejected. Adjustments/damage require an explanatory reason.
- A draft or confirmed order is not a sale and has no stock or revenue effect. An order advance is a customer liability until applied to a posted invoice.
- Delivery, invoice, stock movement, inventory/COGS, receivable and any delivery settlement post atomically. Quantities delivered cannot exceed order balances.
- Historical invoice selling rates, discounts, conversion factors and WAC cost snapshots are immutable. A later rate or cost change cannot rewrite an invoice.
- A sales return must reference the original invoice and cannot exceed unreturned invoiced quantity. Stock is added only when goods are explicitly accepted.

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

Sales return value uses the original invoice selling rate and allocated discount. Accepted goods return at the original invoice cost snapshot; unaccepted goods do not create a stock movement or reverse COGS. Cash refunds are capped at cash received directly against the invoice. The current workflow does not allocate later customer payments to individual invoices, so those later receipts cannot increase an invoice's local cash-refund allowance.

## Costing and exact values

- Product stock is converted to the product-specific base unit. Quantity uses a 1e-6 scale.
- Moving weighted-average rate is stored as micro-paisa per base unit. Cost extensions use integer/BigInt half-up rounding and a 1e12 scale for quantity × rate.
- Line and invoice discounts reduce inventory cost. Freight/loading is allocated across merchandise lines with integer remainders distributed so total capitalized cost equals the receipt total.
- Receipt lines retain unit name, conversion factor, ordered/received quantity, actual rate, discount, freight allocation and capitalized cost. Later purchase rates cannot rewrite them.
- Sales invoice lines retain unit, conversion factor, delivered quantity, price, discount, base quantity and cost snapshot. Partial deliveries create separate delivery challans/invoices and capture the then-current moving weighted-average cost.
- Purchase return settlement uses the original purchase line rate/cost. The returned inventory uses the current moving-average stock value; any difference is posted to Purchase Cost Variance.

## Remaining decisions and scope

Tax, financial-year and period locking, cash/bank account setup, account-opening balances, warehouse/batch/expiry policy, backdating, and central payment allocation rules require accountant/business decisions. Separate goods receipt followed by a later supplier invoice is not implemented; the current local form posts actual receipt and invoice atomically. There is no FastAPI/PostgreSQL backend or synchronization acknowledgement yet: all local financial records remain visibly pending authoritative server validation. Sales invoice corrections are currently made through linked sales returns; a separate invoice reversal workflow and invoice-level allocation of later customer payments are future accounting work.
