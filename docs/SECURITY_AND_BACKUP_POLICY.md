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

Backup/restore is a commercial release gate, not a feature currently claimed as complete.

- Provide user-controlled export and encrypted backup with clear destination and retention behavior.
- Protect backup keys independently from the backup files; do not silently upload backups.
- Verify integrity and restore into a separate test location before claiming recovery.
- Preserve schema versions, attachments, accounting records, checksums and data dictionaries in portable archives where practical.
- Explain that device loss before a verified backup may result in permanent data loss.
- Treat long-term retention as an objective requiring periodic media, format and restore verification, not a guarantee.
