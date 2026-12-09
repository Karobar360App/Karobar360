# Accounting domain boundary

Local purchasing and inventory posting lives in `features/purchases/purchase_repository.dart` over the Drift database. It stores integer-paisa journal lines, micro-paisa weighted-average costs, append-only stock/supplier ledgers, idempotency results and audit events in one SQLite transaction.

The application is offline-only: accounting and stock postings are committed to the local Drift/SQLite database and are not sent to a server. Existing validation-state fields are retained for database compatibility, but they do not represent a remote queue or a requirement to connect. Sales and customer accounting are implemented in their feature repositories.
