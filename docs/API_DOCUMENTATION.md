# API Design Proposal

**Status:** Draft. No FastAPI service or endpoint is implemented in Phase 01.

## Conventions

- Base path `/api/v1`; JSON; typed request/response schemas; UTC timestamps and ISO dates.
- All business queries are scoped to the authenticated user's business and permissions.
- Use pagination, stable UUIDs, consistent validation errors and optimistic record versions.
- Every posting/sync command carries a client-generated idempotency UUID. Repeated requests return the original result.
- Posting endpoints use one database transaction. Return `409 Conflict` on stale version, duplicate business operation or unresolved stock conflict; never overwrite silently.
- Audit sensitive actions and avoid logging credentials, tokens, full account data or private financial details.

## Endpoint groups

| Module | Proposed routes |
|---|---|
| Auth and devices | `POST /auth/login`, `/auth/refresh`, `/auth/logout`; `GET /sessions`; `DELETE /sessions/{id}` |
| Business/access | `GET/PATCH /business/settings`; `/users`; `/roles`; `/permissions` |
| Catalog and stock | `/products`; `/categories`; `/units`; `/products/{id}/units`; `/price-lists`; `GET /inventory/stock`; `/inventory/movements`; `POST /inventory/adjustments` |
| Customers/suppliers | `/customers`; `/customers/{id}/ledger`; `/suppliers`; `/suppliers/{id}/ledger` |
| Sales | `/sales/orders`; `POST /sales/orders/{id}/confirm`; `/sales/deliveries`; `POST /sales/deliveries/{id}/post`; `/sales/invoices`; `/sales/returns` |
| Purchasing | `/purchase-orders`; `/goods-receipts`; `POST /goods-receipts/{id}/post`; `/supplier-bills`; `/purchase-returns` |
| Payments/accounts | `/payments`; `/payments/{id}/allocations`; `/financial-accounts`; `/account-transfers`; `/expenses` |
| Accounting/reports | Read-only `/accounting/journals`, `/reports/sales`, `/reports/stock`, `/reports/customer-balances`, `/reports/supplier-balances`, `/reports/profit` |
| Documents | `GET /documents/{source_type}/{source_id}`; reprint/download only, never post a transaction |
| Synchronization | `POST /sync/operations`; `GET /sync/operations/{id}`; `GET /sync/conflicts`; `POST /sync/conflicts/{id}/resolution` |

## Posting examples

- `POST /sales/deliveries/{id}/post` validates remaining ordered quantity, permission, stock and cost; writes stock movement, invoice/receivable, COGS/revenue journals, audit entry and idempotency result atomically.
- `POST /payments` records one cash/bank event. `POST /payments/{id}/allocations` applies the payment to invoices; any remainder is a separately visible advance.
- `POST /goods-receipts/{id}/post` records actual received stock. Supplier bill recognition is a separate document if the approved policy uses a goods-received-not-invoiced account.

## Security

Authenticate every private endpoint, authorize per business and action server-side, validate all monetary/quantity fields, apply rate limits to login and sensitive operations, and use HTTPS outside local development. Client-side button visibility is not access control.
