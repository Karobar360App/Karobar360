# KAROBAR360
## Software Requirements Specification (SRS), System Architecture & Codex Development Blueprint

**Document Version:** 3.0
**Project Type:** Wholesale Business Management & Accounting System  
**Prepared For:** Software Development using OpenAI Codex  
**Platforms:** Windows Desktop, Android, iOS, Web  
**Primary Language:** Urdu + English  
**Business Location:** Pakistan  
**Currency:** Pakistani Rupee (PKR)  
**Status:** Commercial product specification; delivery status is tracked separately

> Karobar360 is the product/platform name. Saeed Traders is the initial business context and legacy project name. Existing local data and the delivered FR-03 through FR-16 workflows must be preserved during this transition.

---

# 1. Project Overview

## 1.0 Product identity and commercial scope (v3.0)

Karobar360 is intended to become a commercially distributable, multi-tenant business management platform for wholesalers and other small businesses. The current application is an offline Flutter client with local Drift/SQLite accounting workflows. It is not yet a production hosted service: central authentication, tenant isolation, authoritative synchronization, managed backups and subscription enforcement are not implemented. A requirement in this document is not evidence that it has shipped; see `SRS_COVERAGE.md` and `DEVELOPMENT_STATUS.md`.

The first commercial release must prioritize trustworthy accounting and inventory, recoverable data, secure identity, and supportable operations. Advanced intelligence and integrations follow only when they can use real, authorized data and be verified. Never substitute sample transactions, simulated authentication, invented analytics or pretend AI for a functioning capability.

## 1.1 Project Purpose

Saeed Traders is a wholesale/distribution business that sells products to multiple retail shops and customers.

Currently, business records are maintained using handwritten registers, notebooks, paper receipts and manual calculations.

The purpose of this software is to digitize the complete business workflow while keeping the user experience as simple as a traditional handwritten register.

The software must manage:

- Products and inventory.
- Suppliers and purchases.
- Shops and customers.
- Sales and orders.
- Deliveries.
- Customer khata and outstanding balances.
- Supplier balances.
- Payments and advances.
- Cash and bank accounts.
- Expenses.
- Profit and loss reports.
- PDF receipts and printing.
- Business analytics.
- Data security, backup and recovery.
- Offline operations and multi-device synchronization.

## 1.2 Core Product Vision

The software must be:

1. Simple enough for a shopkeeper who has never used accounting software.
2. Accurate enough to manage real business money.
3. Reliable enough for long-term financial record keeping.
4. Flexible enough to support different product units and customer prices.
5. Accessible across desktop, mobile and web.
6. Secure against unauthorized access, accidental deletion and data loss.

**Important principle:** The internal accounting system can be professional and technically advanced, but the user interface must remain simple.

## 1.3 Target Users

- Business owner.
- Sales operator.
- Store/inventory operator.
- Accountant.
- Delivery staff.
- Future employees with different permissions.

Initially, the system may be used by one owner. The architecture must support multiple users later.

---

# 2. Technology Stack

The following stack is the proposed default architecture. Codex must evaluate compatibility before implementation and document any necessary changes.

| Layer | Technology |
|---|---|
| Frontend | Flutter / Dart |
| State Management | Riverpod |
| Navigation | GoRouter |
| Desktop | Flutter Windows |
| Android | Flutter Android |
| iOS | Flutter iOS |
| Web | Flutter Web |
| Local Database | SQLite + Drift |
| Web Local Storage | IndexedDB-compatible implementation |
| Backend | Python FastAPI |
| Central Database | PostgreSQL |
| API | REST / JSON |
| Authentication | Secure token-based authentication |
| Backend ORM | SQLAlchemy |
| Database Migrations | Alembic |
| PDF Generation | Server-side PDF generation |
| Excel Export | XLSX |
| Version Control | Git / GitHub |
| Automated Testing | Pytest + Flutter tests |

### Architecture rules

- Flutter is responsible for presentation and user interaction.
- FastAPI handles business rules, authentication and financial transactions.
- PostgreSQL is the central source of truth.
- SQLite/Drift stores local working data for offline operation.
- Web offline storage must use a suitable browser-supported storage implementation.
- Never assume SQLite works identically across all Flutter platforms.
- Financial calculations must be performed or validated by the backend.
- Frontend calculations are for display only and must not be trusted as the final financial record.

---

# 3. System Architecture

## 3.1 High-Level Architecture

```text
                 FLUTTER APPLICATION
        Windows | Android | iOS | Web
                         |
              Presentation Layer
                         |
              Riverpod State Layer
                         |
              Repository / Data Layer
                    /        \
                   /          \
          Local Database      REST API
          SQLite / Drift         |
          IndexedDB             |
                                |
                         FASTAPI BACKEND
                                |
                     Business Logic Layer
                                |
                     Financial Posting Engine
                                |
                         POSTGRESQL
                                |
                 Backup & Archive Infrastructure
```

## 3.2 Data Ownership

- The business owns all its data.
- The central database is the primary source of truth after synchronization.
- Local databases are working copies.
- Data must be exportable without depending on a particular developer or hosting provider.
- The system must not create vendor lock-in.

## 3.3 Multi-Device Synchronization

The application must support:

- Offline transaction creation.
- Online synchronization.
- Pending synchronization indicators.
- Automatic sync when internet returns.
- Conflict detection.
- Duplicate transaction prevention.
- Sync history and error reporting.

**Critical rule:** Financial records must never use silent last-write-wins synchronization.

If two devices make conflicting financial changes, the system must flag the conflict and require a controlled resolution.

Unsynchronized transactions must remain visible on the originating device until the server acknowledges successful synchronization.

If a device is lost before syncing, its unsynchronized records may be lost. The application must clearly warn users about pending synchronization.

---

# 4. Functional Requirements

## FR-01: Authentication & User Management

The system must provide:

- Secure login.
- Logout.
- Password change.
- Account recovery process.
- Session expiration.
- Device/session management.
- Ability to revoke access from a lost device.
- Multiple user accounts.
- Role-based access control.

### Initial roles

| Role | Permissions |
|---|---|
| Owner | Full access |
| Manager | Business operations and approved reports |
| Accountant | Financial records and reports |
| Sales Operator | Orders, sales and customers |
| Inventory Operator | Products, stock and purchases |
| Delivery Staff | Assigned deliveries and delivery status |

Permissions must be configurable.

A user must not be able to access financial information or perform sensitive actions without permission.

## FR-02: Dashboard

Dashboard should show:

- Today's sales.
- Today's collections.
- Today's purchases.
- Today's expenses.
- Total customer receivables.
- Total supplier payables.
- Current stock value.
- Low-stock products.
- Recent transactions.
- Pending deliveries.
- Pending customer payments.
- Cash and bank balances.

### Dashboard design principles

- Simple cards.
- Large readable numbers.
- Minimal clutter.
- Easy navigation.
- Date filters.
- Urdu and English labels.
- No unnecessary accounting terminology.

## FR-03: Product Management

Each product must support:

- Product name.
- Product code/SKU.
- Barcode (optional).
- Category.
- Brand (optional).
- Description.
- Purchase price.
- Default selling price.
- Minimum selling price warning.
- Base unit.
- Additional selling units.
- Unit conversion.
- Opening stock.
- Minimum stock level.
- Active/inactive status.

### Mixed units

Products may be sold in:

- Pieces.
- Packets.
- Cartons.
- Boxes.
- Kilograms.
- Grams.
- Bags.
- Bottles.
- Dozens.
- Other configurable units.

Each product must have its own conversion rules.

Example:

Product A:
- 1 carton = 12 pieces.

Product B:
- 1 bag = 50 KG.

The software must never assume the same conversion for all products.

Inventory must be calculated internally in a defined base unit.

## FR-04: Inventory Management

Features:

- Opening stock.
- Stock received through purchases.
- Stock deducted through posted deliveries.
- Sales returns.
- Purchase returns.
- Stock adjustments.
- Damaged goods.
- Expired goods (where applicable).
- Stock transfers (future feature).
- Stock movement history.
- Low-stock alerts.
- Physical stock reconciliation.

### Stock rules

- Creating a sales order must not reduce inventory.
- Posting a delivery must reduce inventory.
- Posting a purchase receipt must increase inventory.
- Posting a sales return must increase stock when goods are physically accepted back.
- Posting a purchase return must decrease stock when goods leave the business.
- Every stock adjustment must have a reason and audit record.

Never silently modify historical stock transactions.

## FR-05: Supplier Management

Supplier fields:

- Supplier name.
- Contact person.
- Phone number.
- Address.
- Opening balance.
- Current balance.
- Notes.
- Status.

Supplier profile must show:

- Purchase history.
- Payments made.
- Advances.
- Amount payable.
- Purchase returns.
- Complete supplier ledger.

Use simple labels:

- Humne dene hain.
- Peshgi di.
- Payment ki.
- Baqi balance.

## FR-06: Purchase Management

Purchase workflow:

1. Select supplier.
2. Add products.
3. Enter quantities.
4. Enter purchase rates.
5. Add discounts.
6. Add freight/loading charges where applicable.
7. Enter payment amount.
8. Save purchase.
9. Receive goods into inventory.
10. Generate purchase receipt.

Support:

- Full purchases.
- Partial payments.
- Credit purchases.
- Supplier advances.
- Purchase returns.
- Purchase invoice numbers.
- Purchase history.

### Purchase accounting rules

- A purchase order alone must not increase stock.
- Actual goods receipt must increase stock.
- Supplier payable must be recorded correctly.
- Supplier advances must remain separate from payable balances.
- Freight and directly attributable costs must be included in inventory costing where applicable.

## FR-07: Customer / Shop Management

Each customer/shop must have:

- Shop name.
- Owner/contact name.
- Phone number.
- Address.
- Opening balance.
- Default price list (optional).
- Custom product prices.
- Credit limit (optional).
- Notes.
- Active/inactive status.

Customer profile must show:

- Complete khata.
- Sales history.
- Orders.
- Deliveries.
- Payments.
- Advances.
- Returns.
- Current outstanding balance.

The interface must use familiar terms:

- Khata.
- Humne lene hain.
- Wasooli.
- Peshgi.
- Baqi amount.

## FR-08: Customer-Specific Pricing

Different shops may receive different rates.

Requirements:

- Default product price.
- Customer-specific product price.
- Optional category price list.
- Manual price override with permission.
- Minimum price warning.
- Historical transaction rates must remain unchanged.

When a customer is selected, the system should automatically load that customer's applicable price.

## FR-09: Sales Orders

Workflow:

1. Select customer/shop.
2. Add products.
3. Enter quantities.
4. Load customer-specific prices.
5. Apply discount if allowed.
6. Calculate total.
7. Enter advance payment if received.
8. Save order.
9. Generate order confirmation/receipt.

Sales orders must support:

- Draft.
- Confirmed.
- Partially delivered.
- Fully delivered.
- Cancelled.

An order must not automatically count as completed sales revenue or reduce stock.

## FR-10: Delivery Management

An order may have multiple deliveries.

Example:

- Total order: 10 cartons.
- First delivery: 4 cartons.
- Second delivery: 3 cartons.
- Third delivery: 3 cartons.

The system must track:

- Ordered quantity.
- Delivered quantity.
- Remaining quantity.
- Delivery date.
- Delivery person.
- Delivery status.
- Delivery notes.

A posted delivery must:

- Reduce stock.
- Create the appropriate sales financial posting.
- Update customer receivable.
- Preserve item cost for profit calculation.
- Generate a delivery challan.

Prevent delivery quantity from exceeding the remaining order quantity unless an authorized user approves an exception.

## FR-11: Sales Invoices

A sales invoice must be created from delivered goods or an explicitly authorized direct-sale workflow.

Invoice must include:

- Unique invoice number.
- Customer.
- Date.
- Product details.
- Quantity.
- Unit.
- Rate.
- Discount.
- Subtotal.
- Net total.
- Amount received.
- Previous balance where appropriate.
- Remaining balance.

Support:

- Cash sales.
- Credit sales.
- Partial payments.
- Multiple deliveries.
- Customer advances.
- Sales returns.

## FR-12: Customer Payments & Khata

Payment collection workflow:

1. Select customer.
2. Enter payment amount.
3. Select receiving account.
4. Enter payment method.
5. Add reference/notes.
6. Allocate payment to one or more invoices, if applicable.
7. Save payment.
8. Generate payment receipt.

Payment methods:

- Cash.
- Bank transfer.
- Cheque.
- JazzCash.
- Easypaisa.
- Other configurable methods.

### Payment allocation

One payment may be allocated across multiple invoices.

Example:

Customer pays Rs. 20,000.

- Invoice A: Rs. 10,000.
- Invoice B: Rs. 5,000.
- Invoice C: Rs. 3,000.
- Unallocated advance: Rs. 2,000.

The system must show the unallocated amount separately.

Customer advance must not automatically become sales revenue.

## FR-13: Supplier Payments & Advances

Support:

- Full supplier payments.
- Partial payments.
- Supplier advances.
- Payment allocation to multiple purchases.
- Unallocated supplier advances.
- Supplier ledger.
- Payment vouchers.

Supplier advances and supplier payables must remain separate.

## FR-14: Cashbook & Financial Accounts

Accounts may include:

- Cash in hand.
- Bank accounts.
- JazzCash.
- Easypaisa.
- Other payment accounts.

Features:

- Money received.
- Money paid.
- Account transfers.
- Opening balances.
- Daily account balances.
- Transaction history.
- Reconciliation.

An account transfer must not be counted as income or expense.

## FR-15: Expense Management

Expense categories:

- Rent.
- Electricity.
- Salaries.
- Fuel.
- Transport.
- Loading/unloading.
- Repairs.
- Internet/phone.
- Other expenses.

Features:

- Expense category.
- Amount.
- Date.
- Payment account.
- Description.
- Attachment (optional).
- Receipt/voucher generation.

## FR-16: Sales Returns & Purchase Returns

### Sales return

- Select original invoice.
- Select returned products.
- Enter quantity.
- Enter return reason.
- Record refund or customer credit.
- Update stock only after physical goods are accepted.
- Generate return receipt.

### Purchase return

- Select original purchase.
- Select products and quantities.
- Record reason.
- Adjust supplier payable or refund.
- Reduce stock when goods leave the business.
- Generate return voucher.

## FR-17: Reports

Required reports:

### Daily

- Daily sales.
- Daily collections.
- Daily purchases.
- Daily expenses.
- Daily gross profit.
- Cashbook summary.
- Deliveries.

### Weekly / Monthly

- Sales summary.
- Purchase summary.
- Expense summary.
- Profit reports.
- Customer outstanding balances.
- Supplier outstanding balances.
- Best-selling products.
- Slow-moving stock.

### Inventory

- Current stock.
- Stock valuation.
- Stock movement.
- Low-stock products.
- Damaged goods.
- Expired goods (where applicable).

### Customer

- Customer ledger.
- Customer statement.
- Outstanding invoices.
- Collection history.
- Advance balance.

### Supplier

- Supplier ledger.
- Purchase history.
- Outstanding payments.
- Advance balance.

Every report should support:

- Date filters.
- PDF export.
- Excel export where applicable.
- Printing.
- Permission-based access.

## FR-18: Recovery Center & Payment Reminders

Provide a simple recovery center showing:

- Shops with pending payments.
- Outstanding amounts.
- Oldest unpaid invoice.
- Last payment date.
- Customer contact number.
- Payment follow-up notes.

Optional future feature:

- WhatsApp payment reminders.
- Scheduled reminders.
- Customer statement sharing.

Do not automatically send messages without user confirmation.

## FR-19: Business Intelligence & Alerts

Provide useful warnings:

- Stock running low.
- Customer credit limit exceeded.
- Customer payment overdue.
- Product selling below minimum price.
- Unusually high expenses.
- Large outstanding balances.
- Unusual stock adjustments.
- Pending synchronization.
- Backup failure.

Alerts must be understandable and actionable.

## FR-20: PDF Receipts, Vouchers & Printing

This is a mandatory core feature.

The system must generate clean, simple and professional PDF documents for relevant business transactions.

### Required documents

1. Sales receipt / invoice.
2. Payment received receipt.
3. Purchase receipt.
4. Supplier payment voucher.
5. Sales return receipt.
6. Purchase return voucher.
7. Delivery challan.
8. Customer ledger statement.
9. Supplier ledger statement.
10. Expense voucher.
11. Account transfer voucher.

### Receipt design requirements

Every receipt should contain relevant information:

- SAEED TRADERS business name.
- Business logo (optional).
- Business address and contact number.
- Unique receipt/document number.
- Customer/shop/supplier name.
- Transaction date.
- Transaction time.
- Item name.
- Quantity.
- Unit.
- Rate.
- Amount.
- Discount, if any.
- Total amount.
- Received amount, where applicable.
- Remaining balance, where applicable.
- Previous balance, where appropriate.
- Business stamp.
- Authorized signature area.
- Footer with business name and print date/time.

### Receipt example

```text
              SAEED TRADERS
          Wholesale & Distribution

              SALE RECEIPT
Receipt No: ST-000125

Shop: Al-Rehman General Store
Date: 05-12-2026
Time: 08:30 PM

--------------------------------------
Item          Qty       Rate     Total
--------------------------------------
Product A     2 CTN    1500      3000
Product B     5 PCS     100       500
--------------------------------------

Subtotal:                       3500
Discount:                          0
Total:                          3500

Received:                       1000
Remaining:                      2500

--------------------------------------

       Thank You For Your Business!

          [BUSINESS STAMP]

Printed: 05-12-2026 08:30 PM
Authorized Signature: __________
```

This is only a sample. Final fields must change according to the document type.

### Printing requirements

- A4 paper support.
- Thermal receipt printer support (common 58mm and 80mm widths).
- PDF download.
- Direct printing where supported.
- WhatsApp sharing.
- Reprint previous receipt.
- Print preview.
- Custom business logo and stamp.
- Urdu and English text support.
- Readable fonts and correct Urdu text direction.

### Critical receipt rules

- Reprinting must never create a new sale or payment.
- Original transaction number and date must remain unchanged.
- Reprints should be identifiable as reprints where appropriate.
- Print timestamp may show the actual reprint time.
- A receipt must always be linked to its original database transaction.
- A failed print must not affect financial records.

## FR-21: Business Settings

Owner can configure:

- Business name.
- Logo.
- Business stamp.
- Address.
- Phone number.
- Currency.
- Language.
- Receipt footer.
- Invoice numbering.
- Default receipt format.
- Tax settings, if applicable.
- Financial year.
- Time zone.
- Backup settings.

Initial currency: PKR.

Initial timezone: Asia/Karachi.

---

# 5. Accounting & Financial Rules

This section is critical. Codex must implement these rules as backend business logic and automated tests.

## BR-01: Double-Entry Accounting

Every posted financial transaction must generate balanced accounting journal entries.

Total debit must equal total credit.

The system must not allow an unbalanced journal to be posted.

## BR-02: Customer Advances

Customer advance is a liability/advance balance until it is applied according to the accounting policy.

It must not be counted as sales revenue merely because money was received.

## BR-03: Supplier Advances

Supplier advance must be separate from supplier payable.

## BR-04: Sales Recognition

Sales revenue and cost of goods sold must be recognized according to the configured sale/delivery accounting workflow.

For the default workflow, a posted delivery creates the sale for the delivered quantities.

Receiving payment for an old invoice is not a new sale.

## BR-05: Inventory Costing

Use Moving Weighted Average Cost as the default inventory valuation method.

Formula:

```text
New Average Cost =
(
  Existing Stock Value
  + New Received Stock Cost
)
/
(
  Existing Stock Quantity
  + New Received Stock Quantity
)
```

Historical sale-item cost must be stored as a snapshot when the sale is posted.

Later purchase price changes must not alter historical profit.

Directly attributable freight/loading costs must be included in inventory cost according to the configured policy.

## BR-06: Profit Calculation

```text
Gross Profit = Net Sales - Cost of Goods Sold

Operating Profit = Gross Profit - Operating Expenses
```

The system must distinguish operating profit from final net profit after tax, finance costs and other adjustments.

Reports must not treat cash collection as new sales.

## BR-07: Immutable Posted Transactions

Posted financial transactions must not be silently edited or deleted.

Corrections must use:

- Reversal.
- Credit/debit adjustment.
- Replacement transaction where appropriate.

Every correction must record:

- Original transaction.
- User.
- Date/time.
- Reason.
- Reversal/adjustment reference.

## BR-08: Atomic Posting

A financial transaction must update all relevant records in a single database transaction.

For example, a posted sale may affect:

- Sales invoice.
- Customer ledger.
- Inventory.
- Cost of goods sold.
- Cash/bank, if payment received.
- Accounting journal.
- Audit log.

Either all required changes succeed or none of them do.

## BR-09: Duplicate Prevention

Every financial posting must have a unique transaction identity and idempotency protection.

Repeated API requests or sync retries must not create duplicate payments, sales or deliveries.

## BR-10: Decimal Accuracy

Use exact decimal types for money.

Never use binary floating-point arithmetic for financial calculations.

Store currency amounts with a defined precision and rounding policy.

## BR-11: Date and Time

- Store timestamps consistently in UTC.
- Display local business time using Asia/Karachi.
- Preserve original transaction date/time.
- Do not change historical transaction timestamps when printing or exporting.

---

# 6. Database Design

Codex must design a normalized PostgreSQL schema with migrations.

The following are logical entities, not a final implementation schema. Codex must refine relationships, constraints, indexes and field types before implementation.

## 6.1 Core tables

### Users and access

- users
- roles
- permissions
- user_roles
- role_permissions
- user_sessions
- registered_devices

### Business configuration

- business_settings
- business_locations
- document_sequences
- financial_years

### Products and inventory

- products
- product_categories
- units
- product_units
- warehouses
- inventory_balances
- stock_movements
- stock_adjustments
- stock_adjustment_items

### Suppliers and purchases

- suppliers
- purchase_orders
- purchase_order_items
- goods_receipts
- goods_receipt_items
- purchase_invoices
- purchase_invoice_items
- purchase_returns
- purchase_return_items

### Customers and sales

- customers
- customer_price_lists
- customer_product_prices
- sales_orders
- sales_order_items
- deliveries
- delivery_items
- sales_invoices
- sales_invoice_items
- sales_returns
- sales_return_items

### Payments

- payments
- payment_allocations
- payment_methods
- financial_accounts
- account_transfers

### Accounting

- chart_of_accounts
- journal_entries
- journal_entry_lines
- accounting_periods

### Expenses

- expense_categories
- expenses

### Documents

- generated_documents
- document_templates
- attachments

### Security and synchronization

- audit_logs
- sync_operations
- sync_conflicts
- backup_records
- archive_records

## 6.2 Database requirements

- Primary keys must use stable unique identifiers.
- Financial records must include transaction dates and creation timestamps.
- Foreign keys must enforce relationships.
- Use database constraints for important financial rules.
- Use indexes for frequently searched fields.
- Use soft deletion only for appropriate master data.
- Posted transactions must be immutable.
- Avoid unnecessary duplication of financial data.
- Maintain historical prices and cost snapshots.
- Use migrations for all schema changes.

## 6.3 Entity relationship overview

```text
CUSTOMER
   |
   |---- SALES ORDER
   |         |
   |         |---- ORDER ITEMS
   |         |
   |         |---- DELIVERIES
   |                    |
   |                    |---- DELIVERY ITEMS
   |
   |---- SALES INVOICE
   |         |
   |         |---- INVOICE ITEMS
   |
   |---- PAYMENTS
              |
              |---- PAYMENT ALLOCATIONS

SUPPLIER
   |
   |---- PURCHASE
   |         |
   |         |---- PURCHASE ITEMS
   |
   |---- SUPPLIER PAYMENTS

PRODUCT
   |
   |---- PRODUCT UNITS
   |
   |---- STOCK MOVEMENTS
   |
   |---- PURCHASE ITEMS
   |
   |---- SALES ITEMS

FINANCIAL TRANSACTION
   |
   |---- JOURNAL ENTRY
   |
   |---- AUDIT LOG
```

---

# 7. Security Requirements

The software manages sensitive business and financial information.

Security must be considered from the first development phase.

Requirements:

- Secure authentication.
- Password hashing using a modern password-hashing algorithm.
- HTTPS for network communication.
- Secure token storage on each platform.
- Role-based access control.
- Encrypted backups.
- Encrypted local storage where practical.
- Device/session revocation.
- Rate limiting.
- Input validation.
- Protection against SQL injection.
- Protection against unauthorized API access.
- Audit logging.
- No hardcoded production secrets.
- No passwords or API keys committed to Git.
- No sensitive financial information in application logs.

The backend must validate every sensitive action. Hiding a button in Flutter is not a security control.

---

# 8. Audit Trail

The system must maintain a reliable audit trail.

Record:

- User who performed the action.
- Action type.
- Record type.
- Record ID.
- Date/time.
- Previous values where appropriate.
- New values where appropriate.
- Reason for correction.
- Device/session reference.
- Transaction reference.

Audit logs must not be editable by ordinary users.

---

# 9. Backup, Disaster Recovery & 30-Year Data Preservation

This is a mandatory system requirement.

No responsible developer should promise absolute 30-year data survival. The architecture must maximize recoverability through independent backups, verification, open-format exports and periodic migration.

## 9.1 Backup strategy

Use a 3-2-1-1-0 backup strategy:

- At least 3 copies of important data.
- At least 2 different storage types or independent systems.
- At least 1 offsite copy.
- At least 1 offline or immutable copy.
- 0 unverified backup errors.

Recommended infrastructure:

- Managed PostgreSQL with point-in-time recovery where supported.
- Frequent database backups.
- Write-ahead log archiving where supported.
- Independent encrypted object storage.
- Immutable/versioned backup retention.
- Separate backup credentials and permissions.
- Encrypted offline backup copies.

Exact backup intervals must be selected according to provider capability and cost.

## 9.2 Proposed recovery targets

| Metric | Initial target |
|---|---|
| RPO | 5 minutes |
| RTO | 4 hours |

These are targets, not guarantees. They must be validated with the selected hosting infrastructure and actual disaster-recovery tests.

## 9.3 Device loss

If a laptop or mobile device is lost:

1. Owner logs into a replacement device.
2. Lost device sessions are revoked.
3. Data is downloaded from the central database.
4. Pending server-synchronized transactions are restored.
5. Device configuration is re-established.

Unsynchronized offline transactions cannot be guaranteed recoverable if the original device is destroyed or lost.

## 9.4 Backup verification

The system must:

- Verify backup completion.
- Check backup integrity.
- Maintain backup logs.
- Perform automated restore tests.
- Verify restored record counts.
- Reconcile important financial balances.
- Alert the owner when backup jobs fail.

Creating a backup is not enough. Successful restoration must be tested.

## 9.5 Annual archival

Every financial year, generate a complete archive containing:

- CSV exports.
- JSON exports.
- PDF/A financial reports where feasible.
- Database dump.
- Attachments.
- Data dictionary.
- Schema/version information.
- Currency and timezone information.
- Unit conversion rules.
- Accounting policy documentation.
- Checksums.
- Archive manifest.

Maintain copies in independent cloud storage and encrypted offline storage.

Review archive media and formats every 3–5 years. Perform restoration/migration assessments periodically.

Encryption keys must be securely backed up separately. Losing the encryption keys may make otherwise intact backups inaccessible.

---

# 10. User Interface & User Experience

## 10.1 Design Philosophy

The application must feel familiar to people who currently use paper registers.

Do not build an unnecessarily complex accounting interface.

Use everyday business language.

| Technical Term | User-Friendly Label |
|---|---|
| Receivable | Humne lene hain |
| Payable | Humne dene hain |
| Customer Ledger | Shop ka Khata |
| Collection | Wasooli |
| Advance | Peshgi |
| Sales | Maal Becho |
| Purchase | Maal Khareedo |
| Expense | Kharcha |
| Profit | Munafa |
| Outstanding | Baqi Amount |

## 10.2 Navigation

Suggested main menu:

1. Dashboard
2. Maal Becho
3. Maal Khareedo
4. Shops / Customers
5. Suppliers
6. Products / Stock
7. Deliveries
8. Wasooli
9. Payments
10. Kharcha
11. Reports
12. Settings

## 10.3 Usability rules

- Large readable buttons.
- Clear typography.
- Minimal form fields.
- Searchable lists.
- Simple date filters.
- Clear validation messages.
- Confirmations before sensitive actions.
- No unnecessary popups.
- Consistent navigation.
- Responsive layouts.
- Urdu and English localization.
- Keyboard-friendly desktop interface.
- Touch-friendly mobile interface.

The system must not expose complex accounting details to ordinary users unless their role requires them.

---

# 11. Non-Functional Requirements

| Area | Requirement |
|---|---|
| Reliability | Financial transactions must be atomic |
| Performance | Common screens should load quickly |
| Scalability | Support increasing customers, products and transactions |
| Security | Enforce server-side authorization |
| Availability | Define uptime according to hosting plan |
| Offline | Core workflows should work offline where supported |
| Synchronization | No silent financial conflict resolution |
| Maintainability | Modular codebase |
| Testing | Automated unit, integration and end-to-end tests |
| Portability | Export business records in open formats |
| Localization | Urdu and English |
| Accessibility | Readable fonts and clear controls |

---

# 12. Development Roadmap

Codex must build the software in phases. It must not attempt to implement every module in one operation.

## Phase 0 — Project Foundation

- Inspect development environment.
- Create repository structure.
- Create Flutter project.
- Create FastAPI project.
- Configure PostgreSQL.
- Configure environment variables.
- Set up Git.
- Set up migrations.
- Create development documentation.
- Create automated test structure.

**Deliverable:** Running frontend, backend and database connection.

## Phase 1 — Core Database & Authentication

- Database schema.
- User authentication.
- Roles and permissions.
- Business settings.
- Audit logging.
- Initial migrations.

**Deliverable:** Secure login and business configuration.

## Phase 2 — Products, Customers & Suppliers

- Product management.
- Units and conversions.
- Customer management.
- Supplier management.
- Customer-specific pricing.

**Deliverable:** Complete master data management.

## Phase 3 — Purchases & Inventory

- Purchase workflow.
- Goods receipt.
- Stock movement.
- Purchase returns.
- Inventory valuation.
- Stock reports.

**Deliverable:** Reliable stock management.

## Phase 4 — Sales & Delivery

- Sales orders.
- Partial deliveries.
- Sales invoices.
- Customer ledger.
- Sales returns.
- Customer-specific rates.

**Deliverable:** Complete sales workflow.

## Phase 5 — Payments & Accounting

- Customer payments.
- Supplier payments.
- Payment allocations.
- Customer advances.
- Supplier advances.
- Cashbook.
- Journal entries.
- Financial reconciliation.

**Deliverable:** Accurate financial records.

## Phase 6 — Receipts & Reports

- PDF receipts.
- Invoice printing.
- Thermal printer layouts.
- Business stamp and logo.
- WhatsApp sharing.
- Reports.
- Excel exports.

**Deliverable:** Complete printable business documentation.

## Phase 7 — Offline & Synchronization

- Local database.
- Offline transaction queue.
- Sync engine.
- Conflict management.
- Duplicate prevention.
- Sync status display.

**Deliverable:** Offline-capable multi-device application.

## Phase 8 — Security & Disaster Recovery

- Backup infrastructure.
- Backup verification.
- Restore testing.
- Device revocation.
- Data export.
- Annual archive generation.

**Deliverable:** Production-ready recovery process.

## Phase 9 — Final Testing & Release

- Windows build.
- Android build.
- iOS build.
- Web deployment.
- Integration tests.
- Financial reconciliation tests.
- Performance tests.
- Security review.
- User acceptance testing.

**Deliverable:** Tested release candidate.

---

# 13. Mandatory Acceptance Tests

Codex must write automated tests for these scenarios.

## Test 1: Customer Sale

- Create a customer.
- Create an order for Rs. 10,000.
- Deliver the full order.
- Confirm stock decreases.
- Confirm sales invoice is generated.
- Confirm customer receivable increases by Rs. 10,000 if unpaid.

## Test 2: Partial Delivery

- Create an order for 10 cartons.
- Deliver 4 cartons.
- Confirm remaining quantity is 6 cartons.
- Deliver 3 more cartons.
- Confirm remaining quantity is 3 cartons.
- Verify stock movement.

## Test 3: Customer Advance

- Receive Rs. 5,000 before sale.
- Confirm it is recorded as customer advance.
- Create and deliver a sale of Rs. 8,000.
- Allocate Rs. 5,000 advance.
- Confirm remaining receivable is Rs. 3,000.
- Confirm advance is not counted as new revenue.

## Test 4: Payment Allocation

- Create three unpaid invoices.
- Receive one payment.
- Allocate it across all three invoices.
- Confirm any unallocated balance remains separately visible.

## Test 5: Supplier Purchase

- Purchase 10 cartons at Rs. 1,000 each.
- Receive the goods.
- Confirm stock increases by 10 cartons.
- Confirm supplier payable is correct.

## Test 6: Historical Profit

- Sell a product.
- Store its cost snapshot.
- Later purchase the same product at a different rate.
- Confirm historical sale profit remains unchanged.

## Test 7: Reprint Receipt

- Create and post a sale.
- Generate receipt.
- Reprint the same receipt.
- Confirm no duplicate sale or payment is created.
- Confirm original receipt number and transaction date remain unchanged.

## Test 8: Failed Transaction

- Simulate an error during financial posting.
- Confirm no partial financial or stock update remains.
- Confirm the transaction can safely be retried without duplication.

## Test 9: Offline Synchronization

- Create an offline transaction.
- Confirm it appears as pending sync.
- Reconnect to the internet.
- Synchronize it.
- Confirm exactly one server transaction exists.
- Retry synchronization.
- Confirm no duplicate is created.

## Test 10: Backup Restoration

- Create a backup.
- Restore it in a separate test environment.
- Verify record counts.
- Verify customer balances.
- Verify supplier balances.
- Verify inventory.
- Verify accounting journal balances.

---

# 14. Project Folder Structure

Suggested repository:

```text
saeed-traders/
│
├── frontend/
│   └── Flutter application
│       ├── lib/
│       │   ├── core/
│       │   ├── config/
│       │   ├── routing/
│       │   ├── database/
│       │   ├── services/
│       │   ├── shared/
│       │   ├── features/
│       │   │   ├── auth/
│       │   │   ├── dashboard/
│       │   │   ├── products/
│       │   │   ├── inventory/
│       │   │   ├── customers/
│       │   │   ├── suppliers/
│       │   │   ├── purchases/
│       │   │   ├── sales/
│       │   │   ├── deliveries/
│       │   │   ├── payments/
│       │   │   ├── expenses/
│       │   │   ├── reports/
│       │   │   └── settings/
│       │   └── main.dart
│       │
│       └── test/
│
├── backend/
│   ├── app/
│   │   ├── api/
│   │   ├── core/
│   │   ├── models/
│   │   ├── schemas/
│   │   ├── services/
│   │   ├── repositories/
│   │   ├── accounting/
│   │   ├── inventory/
│   │   ├── sync/
│   │   └── main.py
│   │
│   ├── migrations/
│   └── tests/
│
├── docs/
│   ├── SRS.md
│   ├── ARCHITECTURE.md
│   ├── DATABASE_DESIGN.md
│   ├── API_DOCUMENTATION.md
│   ├── ACCOUNTING_RULES.md
│   ├── SECURITY.md
│   ├── BACKUP_POLICY.md
│   └── DEVELOPMENT_LOG.md
│
├── scripts/
├── .gitignore
└── README.md
```

Codex may refine this structure if it provides a clear architectural benefit. It must document the reason for structural changes.

---

# 15. Codex Development Instructions

The following instructions are mandatory for the AI coding agent.

## 15.1 General Rules

1. Read this complete SRS before writing code.
2. Do not start by generating the entire application.
3. First inspect the repository and environment.
4. Create an implementation plan.
5. Identify missing requirements and assumptions.
6. Build modular, maintainable code.
7. Follow established Flutter and Python conventions.
8. Keep frontend, backend and database responsibilities separate.
9. Never hardcode production secrets.
10. Never bypass backend validation.
11. Never use floating-point arithmetic for financial amounts.
12. Never silently edit or delete posted financial records.
13. Never use last-write-wins for financial synchronization.
14. Never create fake business data in production.
15. Never claim a feature is complete without testing it.

## 15.2 Financial Integrity Rules

Before implementing sales, purchases, payments, inventory or accounting:

- Define the business rules.
- Define journal entries.
- Define stock movements.
- Define transaction boundaries.
- Define rollback behavior.
- Define idempotency behavior.
- Write automated tests.

Financial correctness has higher priority than visual design.

## 15.3 Development Workflow

For each feature:

1. Explain the feature.
2. Identify database changes.
3. Identify API changes.
4. Identify frontend changes.
5. Implement the feature.
6. Run automated tests.
7. Fix errors.
8. Update documentation.
9. Report what is complete and what remains.

Do not proceed to a new major phase while critical tests are failing.

## 15.4 Documentation

Maintain:

- README.md
- SRS.md
- ARCHITECTURE.md
- DATABASE_DESIGN.md
- API_DOCUMENTATION.md
- ACCOUNTING_RULES.md
- SECURITY.md
- BACKUP_POLICY.md
- DEVELOPMENT_LOG.md

Update relevant documentation after each major implementation.

## 15.5 Code Quality

- Use meaningful names.
- Avoid unnecessarily large files.
- Avoid duplicated business logic.
- Use reusable components.
- Use typed API schemas.
- Validate inputs on the backend.
- Handle errors gracefully.
- Add tests for critical calculations.
- Keep secrets out of source control.
- Use migrations instead of manually changing production databases.

---

# 16. First Prompt to Give Codex

**Do not ask Codex to build the complete application immediately.**

Start with this prompt:

```text
You are the lead software architect and senior full-stack engineer
for a wholesale business management system called SAEED TRADERS.

I have provided the complete Software Requirements Specification.

Your first task is NOT to build the complete application.

First, carefully study the SRS and produce:

1. A complete technical architecture.
2. A detailed database schema proposal.
3. An entity relationship diagram.
4. A list of backend API modules and endpoints.
5. A Flutter feature/module structure.
6. A financial transaction posting design.
7. An inventory costing design.
8. An offline synchronization strategy.
9. A security architecture.
10. A backup and disaster recovery plan.
11. A phased development roadmap.
12. A list of unresolved business decisions and assumptions.

Pay special attention to:
- Financial accuracy.
- Double-entry accounting.
- Customer and supplier advances.
- Partial deliveries.
- Customer-specific prices.
- Mixed product units.
- Moving weighted average costing.
- Historical cost snapshots.
- PDF receipts and printing.
- Offline synchronization.
- Duplicate transaction prevention.
- Data integrity and 30-year archival.

Do not make assumptions silently.

If a requirement is ambiguous, document it and propose a safe default.

Do not start coding until the architecture and database proposal
have been reviewed.

The system must be production-oriented, modular, testable and
maintainable.
```

---

# 17. Final Development Principles

The following principles must never be compromised:

1. **Simple UI:** Users should not need accounting knowledge.
2. **Accurate accounts:** Every financial transaction must reconcile.
3. **Reliable stock:** Inventory must match actual posted movements.
4. **Traceability:** Every important action must be auditable.
5. **Safe records:** Backups must be verified and restorable.
6. **No silent data loss:** Offline and synchronization status must be visible.
7. **Business ownership:** Data must be exportable and portable.
8. **Long-term preservation:** Historical records must remain readable through documented exports and periodic migrations.
9. **No fake completion:** Every critical feature must pass its acceptance tests.
10. **Controlled development:** Implement, test and review one phase at a time.

**Project success means that a business owner can replace handwritten registers with this application without losing the simplicity of their existing workflow, while gaining accurate inventory, financial records, reporting, printing and long-term data protection.**

---

# 18. Karobar360 Commercial Platform Requirements (v3.0)

These requirements extend the existing FR-01 through FR-21 specification. They do not authorize destructive schema changes, unreviewed posting behavior, or activation of paid third-party services. Each requirement becomes delivered only when the corresponding coverage entry has implementation and test evidence.

## FR-22 Tenant registration, identity and access

- The hosted service shall support registration and verified sign-in using a real identity implementation. No hard-coded/demo authentication may be represented as secure sign-in.
- Every business-owned API row, command, file and background job shall be bound to a server-issued tenant identifier. The server derives tenant membership and role from authenticated identity, never trusts a client-supplied tenant ID, and rejects cross-tenant reads and writes.
- Tenant membership and roles (owner, administrator, accountant, operator and read-only as configured) shall be checked server-side for every operation. Sensitive identity and tenant changes shall be audited.
- Registration, recovery, session expiry, device revocation and account deletion/export shall have explicit verification and retention rules. Local-only use must remain possible without implying an online identity.

## FR-23 Business branding and FR-24 localization

- An authorized tenant owner may configure a business display name, logo, brand colors and document identity. Branding is tenant-scoped, validated, stored safely and cannot alter historical transaction snapshots or obscure legal amounts.
- The UI shall support Urdu (RTL), English and Roman Urdu labels/help where appropriate. Language selection must not change stored values. Localized dates, number formats, currency, time zone, tax labels and document templates shall be explicit tenant settings; PKR/Pakistan remains the initial default, not a hard-coded assumption for future locales.
- All core flows shall retain a simple, legible bilingual path and keyboard-accessible/manual fallback where device capabilities are unavailable.

## FR-25 AI Business Advisor and FR-26 voice entry

- AI advice, forecasts and extracted content shall use actual authorized tenant data, disclose the relevant data sources and time range, identify estimates/uncertainty, and require opt-in before data leaves the device or tenant-controlled service.
- AI shall not create, edit or post accounting, inventory, payment or customer/supplier records without a user reviewing and explicitly confirming a validated draft. AI output is not accounting evidence.
- Urdu, Roman Urdu and English voice input may produce editable field suggestions. The user must review the transcript and resulting values before saving; voice may not silently submit a financial command. Manual entry is always available.
- No model, voice or paid API may be activated until provider, privacy, retention, security, cost and failure behavior have been reviewed. If unavailable, show a clear unavailable state rather than fabricated responses.

## FR-27 Paper register OCR

- OCR shall retain source-image reference, extraction timestamp, tool/version and field-level confidence/provenance. Low-confidence and ambiguous product/person matches require explicit correction.
- OCR creates a reviewable draft only. It shall never post or silently infer missing money, dates, quantities, identity or accounting entries. The source and corrections remain auditable according to retention policy.

## FR-28 Explainable business health score

- A health score, if offered, shall publish its versioned formula, contributing metrics, date window, coverage, data quality limitations and explanation for each factor.
- Every metric must be derived from persisted, tenant-authorized records. Missing records are unknown, not zero. Forecasts, inferred values and accounting facts must be labeled separately. The score shall not replace financial statements or imply a guarantee.

## FR-29 Recovery intelligence and FR-30 cash-flow forecasting

- Recovery suggestions may rank overdue, real receivables and show aging, source invoice, assumptions and next action. Reminders require user authorization and channel consent; no automated collection claim may be presented as guaranteed recovery.
- Forecasts shall derive from real dated cash, receivables, payables and recurring assumptions, show forecast horizon, source data, exclusions, confidence/uncertainty and scenario assumptions, and never create journal entries or count forecast amounts as actual balances.

## FR-31 Barcode scanning and FR-32 WhatsApp sharing

- Barcode scanning shall resolve only an explicitly configured product identifier and retain manual search/entry fallback. Unknown or ambiguous codes must not create products or financial postings automatically.
- WhatsApp sharing shall be user-initiated, preview the recipient/content and disclose data shared. Direct delivery requires an approved provider, authenticated server integration and opt-in; a local share-sheet handoff must not be described as a confirmed send. Credentials remain in an approved secret store.

## FR-33 Payment integration

- External payment initiation and provider callbacks shall be tenant-bound, authenticated, signature-verified, idempotent and reconciled before they can create a receipt. Pending/failed/unknown provider state shall not be reported as settled cash or reduce an invoice.
- The platform shall not store raw card credentials. Providers, fees, refunds, settlement delays, chargebacks, regulatory obligations and data-processing terms require review before activation.

## FR-34 Digital storefront and FR-35 branches

- A storefront shall expose only tenant-approved catalog, availability and pricing. A cart/order is not a delivery, inventory reservation, sale or receivable until an authorized posting workflow validates it.
- Branch-aware records shall carry tenant and branch identity, enforce branch permissions and preserve consolidated and branch ledgers. Inter-branch stock movements and cash transfers require linked, auditable double-entry postings. Existing single-location data must be assigned through a reviewed, non-destructive migration.

## FR-36 Subscription readiness

- Domain boundaries may model plan/entitlement checks, usage measurements and subscription status for future server enforcement. No paid plan, billing provider, subscription checkout or recurring charge is activated by this requirement.
- Entitlements shall be enforced by the authoritative server, fail safely and never cause data deletion. Downgrade, trial expiry, grace-period, offline access, export and cancellation behavior must be specified before billing activation.
- No external paid service may be provisioned or billed without explicit commercial approval.

## NFR-Commercial: isolation, data protection and operations

- Tenant isolation shall be proven with adversarial API/database tests, including guessed identifiers, bulk endpoints, files, search, exports, sync retries and background tasks. Application filters alone are insufficient; database constraints/policies should provide defense in depth.
- All transport must use current TLS. Server data and backups must be encrypted at rest; backup keys must be managed separately from backup artifacts. Restore tests, retention, key rotation, incident response, data export/deletion and recovery objectives must be documented before production onboarding.
- Offline commands remain provisional and visibly `pending_server_validation` until an authoritative server acknowledges them. Conflicts must be reviewable; no financial last-write-wins behavior is allowed.
- Schema changes must use additive/non-destructive migrations with upgrade, rollback/recovery, backup-restore and historical-data tests. Never put credentials, customer data, business databases, backup archives or signing keys in source control or CI artifacts.

Commercial phasing and acceptance gates are maintained in [PRODUCT_ROADMAP.md](../PRODUCT_ROADMAP.md), [COMMERCIAL_STRATEGY.md](../COMMERCIAL_STRATEGY.md) and [RELEASE_PLAN.md](../RELEASE_PLAN.md).
