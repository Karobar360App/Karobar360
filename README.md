<h1 align="center">
  Karobar360
  <br />
  <sub>Offline-First Multi-Trade Business &amp; Accounting Suite</sub>
</h1>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-App-02569B?logo=flutter&logoColor=white" />
  <img alt="Dart 3.9+" src="https://img.shields.io/badge/Dart-3.9%2B-0175C2?logo=dart&logoColor=white" />
  <img alt="Riverpod" src="https://img.shields.io/badge/State-Riverpod-167D9A" />
  <img alt="Drift SQLite" src="https://img.shields.io/badge/Storage-Drift%20%2B%20SQLite-003B57" />
  <img alt="Offline-first" src="https://img.shields.io/badge/Network-Offline--first-2E7D32" />
  <img alt="English and Urdu" src="https://img.shields.io/badge/Language-English%20%26%20Urdu-8A2BE2" />
</p>

Karobar360 is a private, local-first business and accounting app for shopkeepers and service businesses. It brings products, stock, purchases, cash sales, customer credit, supplier balances, and everyday financial records together in a bilingual Flutter app—with no account or hosted service required for core workflows.

> **Designed for real shops:** keep working on the device, tailor product and bill details to your trade, and print or share branded customer receipts.

## Why Karobar360?

### Offline-first, multi-business workspace

- Create and switch between local business profiles. A device-side profile registry selects a local Drift/SQLite database for the active workspace; the initial `current` workspace uses the registry database.
- Core product, inventory, purchase, sales, customer, supplier, and financial workflows need no internet connection or hosted service.
- Records remain on the device unless the owner explicitly exports or shares a backup or document. There is no cross-device synchronization.

### A business customizer for different trades

Start with a general setup and adjust it for wholesale and retail, mobile repair, garments and tailoring, hardware, jewellery, salons and clinics, pharmacy, or another local trade.

- Add brands, measurement units, and item or bill tags.
- Mark products as services so they can be billed without stock movements.
- Add up to two custom bill fields, such as IMEI/serial, size, carat, or batch.
- Choose a business language, accent color, logo, and stamp.

### Counter sales, credit, and due-date follow-up

- Record walk-in cash sales at the Quick Cash Counter, or create orders and invoices for account customers.
- Track customer Udhaar and supplier balances through local ledgers.
- Show local account codes such as `C-1001` for customers and `S-2001` for suppliers.
- Set invoice due dates, review the due-date calendar and countdowns, and choose to call or open a pre-filled WhatsApp reminder.

### Branded receipts and statements

- Generate A4 invoices and 80 mm thermal receipts using the offline PDF package.
- Include business identity, an uploaded logo or automatic monogram, customer and item details, custom tags/fields, totals, and an official date-marked stamp.
- Use the bundled `NotoNaskhArabic` font for Urdu PDF output.

### Financial records and recovery tools

- Store money as integer paisa and quantities as scaled integers.
- Post sales and financial activity through local database transactions and double-entry journals.
- Correct supported entries with linked reversal/undo actions; review the local activity audit trail.
- Protect a workspace with an optional four-digit owner PIN.
- On native platforms, create rolling daily safety backups (five retained snapshots) and explicitly export or restore `.k360backup` files with SHA-256 checksum verification. Backup and restore are not available in the web app.

### English, Urdu, and an optional Islamic calendar card

Switch the app between English and Urdu. The dashboard’s Hijri date and daily Barkat card is on by default and can be hidden from the card or switched off in Settings; the Gregorian day and date remain visible.

## Screenshots

No in-app screenshots are currently committed (the existing PNG files are platform icons and launch assets). Add captures to `docs/screenshots/` using the filenames below; the gallery will display each image as soon as it is added.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/dashboard.png" alt="Dashboard screenshot — add docs/screenshots/dashboard.png" width="100%" />
      <br /><strong>Dashboard</strong><br />Daily overview, sales, balances, and due reminders.
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/sales-pos.png" alt="Quick Cash Sale screenshot — add docs/screenshots/sales-pos.png" width="100%" />
      <br /><strong>Quick Cash Sale &amp; POS</strong><br />A focused counter flow for walk-in sales.
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/pdf-receipt.png" alt="Branded PDF receipt screenshot — add docs/screenshots/pdf-receipt.png" width="100%" />
      <br /><strong>Branded PDF receipt</strong><br />A4 invoice or 80 mm thermal receipt.
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/udhaar-alerts.png" alt="Udhaar alerts screenshot — add docs/screenshots/udhaar-alerts.png" width="100%" />
      <br /><strong>Udhaar alerts &amp; due calendar</strong><br />Review upcoming and overdue customer balances.
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/settings-customizer.png" alt="Visual business customizer screenshot — add docs/screenshots/settings-customizer.png" width="100%" />
      <br /><strong>Visual business customizer</strong><br />Set up branding, service billing, units, and bill fields.
    </td>
    <td width="50%" align="center">
      <em>Add another product screenshot here when available.</em>
    </td>
  </tr>
</table>

## Technology and architecture

| Area | Implementation |
| --- | --- |
| Application | Flutter Material UI; Dart SDK constraint `^3.9.2` |
| State and dependencies | `flutter_riverpod` `^3.3.2` |
| Local data | Drift `2.28.1`, `drift_flutter` `0.2.4`, and SQLite; schema migrations preserve existing local records |
| Web database runtime | Bundled `sqlite3.wasm` and `drift_worker.js` |
| PDF and printing | `pdf` `^3.12.0`, `printing` `^5.14.3`, bundled Urdu font |
| Backup integrity | `crypto` `^3.0.6` for SHA-256 checksums |
| File and sharing actions | `file_selector` `^1.1.0`, `share_plus` `^12.0.2` |
| External contact actions | `url_launcher` `^6.3.2` for owner-initiated calls and WhatsApp reminders |

```text
Flutter screens
    ↓
Riverpod providers
    ↓
Feature repositories
    ↓
Drift ── SQLite (local workspace data)
```

Money is represented in integer paisa (`100` paisa per rupee); quantities use a scaled integer representation. Financial corrections are recorded as linked reversals rather than silently rewriting posted history.

### Repository layout

```text
frontend/
  lib/
    app/                 App startup and responsive navigation
    core/
      backup/            Local backup and restore
      business/          Business customization preferences
      database/          Drift schema, migrations, and providers
      localization/      English and Urdu locale support
      security/          Local workspace PIN
    features/            Sales, products, stock, customers, suppliers,
                         purchases, payments, and Settings
    shared/widgets/      Reusable identity, reminder, and setup widgets
  test/                  Focused Flutter tests
  android/ ios/ web/ windows/
docs/
  screenshots/           Product screenshot gallery assets
```

## Getting started

Install the Flutter SDK (Dart `^3.9.2`) and the platform tools for your target. Run commands from the Flutter package directory:

```powershell
cd frontend
flutter pub get
```

### Run locally

```powershell
# Windows desktop (requires Visual Studio with Desktop development with C++)
flutter run -d windows

# Web in Chrome
flutter run -d chrome

# Android: connect a device or start an emulator, then select its device ID
flutter devices
flutter run -d <device-id>
```

### Build release artifacts

```powershell
# Android APK (Android SDK required)
flutter build apk --release

# Windows desktop (Visual Studio C++ workload and Windows SDK required)
flutter build windows --release

# Web
flutter build web --release
```

Build outputs are written under `frontend/build/` and should not be committed. iOS builds require macOS and Xcode.

### Run tests

```powershell
flutter test
```

## Author and beta feedback

**Malik Waqas Haider** · Software Engineering, SZABIST Islamabad<br />
GitHub: [@Waqashaider512](https://github.com/Waqashaider512)

For beta feedback, bug reports, or feature ideas:

- [Send feedback on WhatsApp](https://wa.me/923188686688)
- [Open a GitHub issue](https://github.com/Waqashaider512/Karobar360/issues)

## Project documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Database design](docs/DATABASE_DESIGN.md)
- [Accounting rules](docs/ACCOUNTING_RULES.md)
- [Security and backup policy](docs/SECURITY_AND_BACKUP_POLICY.md)
- [Software requirements](docs/SRS.md)
- [Product roadmap](PRODUCT_ROADMAP.md)
- [Release plan](RELEASE_PLAN.md)
