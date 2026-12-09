# API Scope Decision

Karobar360 is an offline-only desktop/mobile application. The hosted REST API proposal has been retired and is not part of this product architecture. No API server, registration, remote authentication, email verification, PostgreSQL service or synchronization client is included.

The Flutter application reads and writes local business records through Drift/SQLite repositories. Core product, inventory, sales, purchasing, khata and payment workflows must not require network availability. Any future external integration would require a separately approved product decision and must remain optional for core work.
