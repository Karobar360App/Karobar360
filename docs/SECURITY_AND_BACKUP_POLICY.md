# Security and Backup Policy

This is the initial policy boundary for a future financial application. It does not claim that authentication, encrypted local storage, backup jobs or recovery are implemented in Phase 01.

## Security requirements

- Hash passwords using a modern password hashing function (recommended Argon2id); never store plaintext passwords.
- Require HTTPS in deployed environments. Keep development secrets in ignored `.env` files and commit only placeholder examples.
- Use short-lived access tokens, rotating/revocable sessions and device/session revocation.
- Store client credentials in platform secure storage; do not put tokens in ordinary preferences or logs.
- Enforce permission checks on the backend for every read/write of sensitive data.
- Validate and authorize every posting on the server; use parameterized ORM/database operations.
- Rate-limit authentication and sensitive endpoints. Avoid exposing private balances or identifiers in error logs.
- Maintain append-only audit records with actor, action, UTC time, device/session, target, reason and source transaction.
- Posted journals and stock movements are immutable; corrections reference original records.
- Use least-privilege database and backup identities. Separate backup encryption keys from the backup objects.
- Do not commit business records, credentials, local databases, signing keys or backups.

## Offline data

Encrypt local sensitive data where supported by the selected platform storage. Pending financial commands must be clearly marked and retained until acknowledged. Revoking a device blocks future API access; local unsynchronized records on a lost device may not be recoverable and this limitation must be explained to users.

## Backup and recovery targets

The SRS proposes RPO 5 minutes and RTO 4 hours. Treat these as targets that depend on hosting tier, replication, WAL/PITR availability, geography and budget. No paid service should be provisioned without explicit user approval.

Recommended design:

- Follow 3-2-1-1-0: three copies, two storage types/systems, one offsite, one offline or immutable, zero unverified errors.
- Keep encrypted managed-database backups/PITR plus an independent encrypted export/object-storage copy and an offline copy.
- Use separate credentials and retention policy for backups.
- Log backup completion and integrity verification; alert on failure.
- Restore automatically into an isolated test environment and reconcile record counts, customer/supplier balances, inventory and journal totals.
- Keep annual portable archives containing CSV/JSON, database dump, attachments, schema/data dictionary, policy/timezone/unit metadata, checksums and manifest; produce PDF/A reports where feasible.
- Review media, encryption keys and formats periodically; perform restoration/migration assessments at least annually.

Thirty-year retention is an objective, not an absolute survival promise. Keep keys recoverable separately, document schema versions and periodically migrate archives to supported media/formats.
