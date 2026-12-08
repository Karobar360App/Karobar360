# SAEED TRADERS — Project Master Specification

This document preserves the planned scope and safeguards for the full product. The current Phase 01 deliverable is only the Flutter application foundation and shell. A listed module is a plan, not a claim that the functionality exists.

## Planned business modules

1. **Smart Dashboard** — genuine daily sales, collections, purchases, expenses, receivables, payables, stock, deliveries and alerts; no fabricated figures.
2. **Shops and Customers** — contact details, credit limits, opening balances, notes and customer history.
3. **Suppliers** — contacts, opening balances, purchase history, payable and advance history.
4. **Products and Categories** — SKU/barcode, categories, status, base unit, stock thresholds and product history.
5. **Rate Management** — default and customer-specific prices, effective dates, authorized overrides and preserved historical rates.
6. **Sales** — orders, partial deliveries, invoices, discounts, credit/cash sales, returns and immutable posting history.
7. **Purchases** — purchase orders, goods receipts, supplier bills, direct costs, partial payment and returns.
8. **Orders and Bookings** — draft/confirmed/cancelled states, fulfilment progress and no stock reduction before a posted delivery.
9. **Digital Khata** — dated customer ledger, receivables, customer advances, statements and allocation history.
10. **Payments** — receipts and disbursements by account/method, references, allocations, reversals and vouchers.
11. **Advance, Down Payment and Installments** — separately tracked advances and controlled allocations; advances are not revenue.
12. **Stock and Godown** — configurable product units, conversions, stock movements, valuation, locations and reconciliation.
13. **Returns and Damage** — linked returns, reason, physical disposition, damaged/expired quantities and auditable adjustments.
14. **Business Expenses** — categorized expenses, payment account, attachment and printable voucher.
15. **Cash and Bank** — opening balances, receipts, payments, transfers and reconciliations; transfers are not income or expense.
16. **Delivery and Dispatch** — partial deliveries, assigned staff, challans and delivery status.
17. **Profit and Loss** — separate sales, gross profit, operating profit and net profit calculations with documented accounting policy.
18. **Payment Recovery and Reminders** — overdue balances, oldest unpaid item, follow-up notes and user-confirmed messaging only.
19. **Smart Business Warnings** — losses, overdue balances, credit limits, low stock, unusual costs/adjustments and backup/sync errors.
20. **Reports and Daily Closing** — sales, collections, purchases, expenses, stock, ledgers, cashbook and close/reconciliation reports.
21. **Staff and Permissions** — role-based, server-enforced access with sensitive-action controls and audit trail.
22. **Security, Backup and Synchronization** — session/device revocation, offline queue, conflicts, verified encrypted backups, recovery and archives.

## Non-negotiable requirements

- Use exact fixed-point/decimal arithmetic for all posted money; never binary floating point. Define rounding and precision before financial implementation.
- Enforce balanced double-entry journals for posted financial events.
- Support mixed product units using product-specific conversions to a stable base unit.
- Support customer-specific rates and preserve historical sale and purchase prices.
- Correct posted transactions through linked, auditable reversals or adjustments.
- Never silently edit or delete posted financial or stock records.
- Report daily sales, gross profit, net profit and cash movement as distinct measures. Collections are not new sales.
- Show loss warnings and overdue payment reminders based on actual records.
- Keep offline-created transactions visible as pending until server acknowledgement.
- Detect conflicts and duplicates; never silently use last-write-wins for financial records.
- Encrypt independent backups and test restoration. Target the 3-2-1-1-0 backup strategy.
- Treat 30-year archival as a retention objective supported by periodic migration and restore verification, not a guarantee.
- Preserve portable records using SQLite and open exports such as CSV, JSON and PDF/A where feasible.
- Provide customer-specific printable PDFs with unique document numbers, business identity/stamp, original transaction date/time, payment detail and balance. Reprints must not post transactions.
- Plan A4, A5 and supported 58/80 mm thermal print layouts; confirm printer support per platform.
- Support paper-register opening balances with source date and balancing entry; never enter balances by silently changing a current total.
- Keep the interface simple, bilingual Urdu/English and correct in RTL/LTR layout.
- Do not create fake statistics, transactions, balances, or working-feature claims.
- Never commit credentials, private business data, database files, exports or backups.

## Product defaults

- Business location: Pakistan.
- Currency: PKR.
- Business timezone: Asia/Karachi.
- Platforms: Windows desktop, Android, iOS and Web.
- UI languages: Urdu and English.
- Central database target: PostgreSQL; local offline storage must be platform compatible.

See `SRS.md` for the complete source requirements and `ARCHITECTURE.md` for the proposed technical boundaries.
