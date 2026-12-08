# Accounting domain boundary

Local purchasing and inventory posting currently lives in `features/purchases/purchase_repository.dart` over the Drift database. It stores integer-paisa journal lines, micro-paisa weighted-average costs, append-only stock/supplier ledgers, idempotency results and audit events in one SQLite transaction.

The local records are working/offline records marked `pending_server_validation`. FastAPI/PostgreSQL authorization, authoritative financial validation, user identity and synchronization are not implemented. Sales and customer accounting remain out of scope for this phase.
