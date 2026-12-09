# Database Design Proposal (Historical)

**Status:** This document describes a retired hosted/PostgreSQL proposal and earlier implementation phases. It is not the current architecture. Karobar360 is an offline-only application using local Drift/SQLite; no central PostgreSQL, server validation, API, or synchronization is part of the product. The historic phase notes below must not be used as current operational guidance.

## Historical hosted-design principles

- PostgreSQL is the central source of truth after synchronization; local stores are client working copies.
- Use UUID primary keys and a required `business_id` on business-owned rows.
- Keep source documents, subledgers, stock movements, journals and audit events linked by foreign keys.
- Posted financial/stock events are immutable. Correct by linked reversal/adjustment.
- Use database transactions for each posting and unique idempotency keys for retries.
- Use `NUMERIC` for money, rates, cost, quantity and conversions; never binary floats. Exact precision and rounding policy remain an approval decision.
- Use UTC timestamps with separate business transaction dates and Asia/Karachi presentation.
- Protect tenant scope using business-scoped unique constraints and server-side query filters.
- Treat materialized balances as rebuildable caches, not the source of truth.

## Proposed entities

| Domain | Entities and key relations |
|---|---|
| Business/access | `businesses`; `business_settings`; `business_locations`; `financial_years`; `document_sequences`; `users`; `roles`; `permissions`; `user_roles`; `role_permissions`; `user_sessions`; `registered_devices` |
| Product/unit | `products`; `product_categories`; `units`; `product_units(product_id, unit_id, to_base_factor, effective period)`; optional `warehouses` |
| Inventory | Append-only `stock_movements(product_id, warehouse_id, base_quantity, unit_cost, source_type, source_id)`; `stock_adjustments` and items with mandatory reason; rebuildable `inventory_balances` projection |
| Customer/pricing | `customers`; `price_lists`; `customer_price_lists`; `customer_product_prices` with effective dates and authorization metadata |
| Sales | `sales_orders`; `sales_order_items`; `deliveries`; `delivery_items`; `sales_invoices`; `sales_invoice_items`; `sales_returns`; `sales_return_items` |
| Supplier/purchase | `suppliers`; optional `purchase_orders`; `purchase_order_items`; `goods_receipts`; `goods_receipt_items`; `supplier_bills`; `supplier_bill_items`; `purchase_returns`; `purchase_return_items` |
| Payment/account | `financial_accounts`; `payment_methods`; `payments`; `payment_allocations`; `account_transfers`; `expense_categories`; `expenses` |
| Accounting | `chart_of_accounts`; `journal_entries`; `journal_entry_lines`; `accounting_periods`; customer/supplier subledger entries linked to documents and control accounts |
| Governance | `audit_logs`; `sync_operations`; `sync_conflicts`; `attachments`; `generated_documents`; `backup_records`; `archive_records` |

## Relationships

```mermaid
erDiagram
  BUSINESS ||--o{ CUSTOMER : owns
  BUSINESS ||--o{ SUPPLIER : owns
  BUSINESS ||--o{ PRODUCT : owns
  CUSTOMER ||--o{ SALES_ORDER : places
  SALES_ORDER ||--|{ SALES_ORDER_ITEM : contains
  SALES_ORDER ||--o{ DELIVERY : fulfilled_by
  DELIVERY ||--|{ DELIVERY_ITEM : contains
  DELIVERY ||--o{ SALES_INVOICE : generates
  SALES_INVOICE ||--|{ SALES_INVOICE_ITEM : contains
  SUPPLIER ||--o{ PURCHASE_ORDER : receives
  PURCHASE_ORDER ||--o{ GOODS_RECEIPT : fulfilled_by
  GOODS_RECEIPT ||--|{ GOODS_RECEIPT_ITEM : contains
  SUPPLIER ||--o{ SUPPLIER_BILL : issues
  CUSTOMER ||--o{ PAYMENT : pays
  SUPPLIER ||--o{ PAYMENT : paid_to
  PAYMENT ||--o{ PAYMENT_ALLOCATION : allocated
  SALES_INVOICE ||--o{ PAYMENT_ALLOCATION : settled_by
  SUPPLIER_BILL ||--o{ PAYMENT_ALLOCATION : settled_by
  PRODUCT ||--o{ PRODUCT_UNIT : sold_in
  PRODUCT ||--o{ STOCK_MOVEMENT : moved
  JOURNAL_ENTRY ||--|{ JOURNAL_ENTRY_LINE : contains
  DELIVERY ||--o{ JOURNAL_ENTRY : posts
  GOODS_RECEIPT ||--o{ JOURNAL_ENTRY : posts
  PAYMENT ||--o{ JOURNAL_ENTRY : posts
```

## Constraints and indexing

- Unique `(business_id, document_type, document_number)` and `(business_id, idempotency_key)`.
- Foreign keys from all document lines, allocations, journal source references and movement source references.
- Check constraints for positive quantities, nonnegative conversion factors, valid state transitions where enforceable, and allocation totals not exceeding payment/document balances.
- Journal posting must reject entries unless debit total equals credit total.
- Index `(business_id, transaction_date)`, customer/supplier/date, product/date, status/date, document number, sync state and source document.
- Use soft deletion only for master records without posted history. Never cascade-delete posted records.
- Version master records and drafts for conflict detection; use row locks/serializable safeguards around stock and posting balances.

## Proposed transaction ER flow

An order is operational intent. A goods receipt or delivery is the physical movement. A supplier bill or customer invoice records the payable/receivable. A payment is a separate cash event; allocations link it to one or more open documents. Each posted financial event creates balanced journal lines and audit evidence. Stock movements record base-unit quantity and cost. The exact distinction between receipt and supplier bill must be approved before schema implementation.

## Phase 02 — Product management (FR-03) local implementation

- Added Riverpod providers for the local Drift database, product repository and live product list.
- Added SQLite product and product-unit tables. Prices are persisted as integer paisa; quantities and product-specific conversions use six-decimal scaled integers to avoid binary floating-point arithmetic.
- Added product create/edit, search by name/SKU/barcode, active/inactive filtering, category/brand/description, prices, minimum-price warning, base unit, per-product selling units, opening stock and minimum-stock warning.
- Opening stock is fixed after product creation. Changing it would be a historical inventory mutation; stock adjustments belong to FR-04 and must be recorded there.
- Product SKU and barcode are unique (case-insensitive repository validation), product unit names are unique per product, conversions must be positive, and draft values cannot contain negative prices or stock.
- This is local working-copy product master data. No API, central PostgreSQL, category master, audit/sync queue, stock movement ledger, or FR-04 posting is implemented in this phase. Server validation remains required by the architecture before multi-device/production use.

## Local master data schema (Phase 03)

Drift schema v2 adds `suppliers`, `customers`, `customer_product_prices`, and `customer_category_prices` to the existing product tables. Migration v1→v2 only creates these tables and leaves existing product/unit rows intact. Customer product and category rates are append-only versions; a null rate retires the active override while retaining earlier rates. Customer and product foreign keys use restrictive delete behavior so rate history cannot be orphaned.

No opening/current balance columns are present on supplier or customer master records. Those balances must be created later by audited accounting postings. Sales histories and transaction snapshots are not yet persisted because the sales workflow has not been started; the pricing resolver returns an immutable quote value that future order/invoice code can snapshot.

Unit rates are stored as paisa per base/additional selling unit. When a base-unit rate is used for a larger selling unit, the resolver applies that product's conversion factor using integer arithmetic and rounds half-up to the nearest paisa. The exact unit override is already a selected-unit rate and is not converted again. See `SRS_COVERAGE.md` for the precedence and scope.

## Local inventory and purchase schema (Phase 04)

Drift schema v3 added append-only stock movements, balanced journal headers/lines, audit events, idempotency records, purchase orders/items, purchase receipts/items, supplier ledger entries, purchase returns/items and stock adjustment headers/items. Schema v4 adds `purchase_returns.cash_refund` with a non-destructive default for existing return records. Opening product stock existing before the ledger is seeded once by the v2→v3 upgrade; product data and existing product units remain intact.

Quantity and conversion columns store millionths. Money is integer paisa. Moving-average unit cost stores micro-paisa per base unit. Supplier payable and advance balances are projections from append-only ledger rows, and inventory summary is a projection of stock movements. No master-row balance is user-editable.

Receipt posting writes the invoice/receipt, line snapshots, stock movement, supplier payable/advance deltas, balanced journal, audit record and unique idempotency result in a single SQLite transaction. Unique supplier/invoice number and idempotency constraints prevent duplicate local posting. Foreign keys restrict deleting products, suppliers, receipts or journals that have dependent history. Historical implementation phases used a `pending_server_validation` database default. That legacy field remains for schema compatibility only; current UI describes records as saved locally, and there is no server validation or sync queue.

The current workflow records actual goods receipt and supplier invoice together. Separate receipt-before-bill accrual and its goods-received-not-invoiced control account remain a future schema/API extension, rather than being represented by a fake accrued balance.
