# Local Security and Backup Policy

Karobar360 stores business records on the user's device. The application has no online accounts, remote authorization, hosted database, or automatic data transfer. The app must clearly explain local-data and device-loss risks.

## Local security requirements

- Never store passwords, API tokens or server secrets; online authentication is not part of this product.
- Keep local database access within repository boundaries and validate every input before financial posting.
- Use parameterized Drift queries and database constraints. Posted journals and stock movements are immutable; corrections link to originals.
- Preserve balanced journals, idempotency, append-only audit events and transactional rollback.
- Do not log sensitive financial or customer details unnecessarily.
- Never commit customer/business records, local database files, exports, backups or signing keys.
- Review platform storage and file permissions on each supported desktop/mobile target. Device compromise can expose locally stored data.

## Backup and recovery

The local Flutter app creates a daily SQLite snapshot on startup and retains the five
most recent daily safety backups. Users can export/share a `.k360backup` file or
restore one from Settings. The archive contains a versioned SHA-256 checksum, which
is checked before the staged SQLite database is integrity-checked and installed.
Restore closes the active database and keeps a rollback copy until the replacement
is in place. Backups remain on-device unless the user explicitly exports or shares
one.

These backups are **not encrypted**. Treat exported files as sensitive business
records and store/share them only with trusted recipients. Device loss before a
verified export may result in permanent data loss. Encryption, key management and
long-term retention remain separate release considerations; checksum verification
detects corruption but does not authenticate who created a backup.
