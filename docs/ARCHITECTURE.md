# Karobar360 Architecture

## Product boundary

Karobar360 is an offline-only local business application for desktop and mobile. Core functionality must work without internet access, registration, SMTP, hosted services or background network work. The app does not upload business records or synchronize multiple devices.

The former FastAPI/PostgreSQL experiment and Flutter online-authentication flow have been removed. No backend source or online credential storage remains in this repository.

## Application shape

```text
Flutter / Material 3
  app shell → feature pages → Riverpod providers → repositories
                                              ↓
                                       Drift / SQLite
```

- **Flutter** owns UI, input validation, locale behavior and responsive desktop/mobile layouts.
- **Riverpod** provides dependency injection and feature state.
- **Drift/SQLite** persists local business, inventory, sales, purchasing, party-ledger and financial records.
- Feature repositories own commands and reads; UI does not write database records directly.
- The application starts directly into the local app shell. There is no remote authentication or business-selection gate.
- Existing local data and additive migrations must be preserved across upgrades.

## Accounting and data boundaries

- Money is integer paisa; quantity and unit conversions use scaled integers.
- Each financial posting uses a local SQLite transaction for source records, ledger effects, journal entries, stock movements, idempotency and audit rows.
- Journals must balance. Stock and posted financial history are append-only; corrections are linked reversals/adjustments.
- Balances derive from local ledgers and journal entries, not editable totals.
- Existing `validation_state` columns remain for compatibility; they do not represent a remote queue or server dependency.
- No local record is automatically transferred off-device. Export and backup must be explicit and user-controlled.

## Source layout

```text
frontend/lib/
  app/                 app bootstrap and responsive shell
  core/config/         business defaults
  core/database/       Drift schema, migrations and providers
  core/accounting/     accounting boundaries and rules
  core/localization/   Urdu/English locale behavior
  core/sync/           reserved boundary; no active sync implementation
  features/            feature pages and local repositories
  shared/widgets/      reusable UI components
```

## Recovery and security

Local financial data makes the user's device a critical data store. Protect it through platform file permissions, validation, transactional writes, additive migrations and tested backups. Encrypted export/backup and a demonstrated restore remain commercial release gates. Device loss before a verified backup may result in data loss and must be clearly disclosed.

There are no stored passwords, access tokens, API keys or online credentials because the product has no online authentication or API. Do not introduce silent network transfer or a last-write-wins synchronization path.

## Supported platforms

- Windows desktop requires Flutter's supported Visual Studio C++ workload and Windows SDK.
- Android requires Android SDK components and a compatible JDK.
- iOS signing/release requires macOS and Xcode.
- Web remains a client target where local Drift persistence is available; verify browser offline persistence on supported targets.
- Urdu glyph shaping and printing must be validated on actual devices and printers.

## Deferred capabilities

Printing, exports, encrypted backup/restore, reporting improvements and offline usability are prioritized. Cloud accounts, central databases, multi-device synchronization, server-side authorization and online subscription enforcement are outside this architecture.
