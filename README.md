<h1 align="center">
  Karobar360
  <br />
  <sub>Offline-First Business &amp; Accounting Suite</sub>
</h1>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.35.7-02569B?logo=flutter&logoColor=white" />
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.9.2-0175C2?logo=dart&logoColor=white" />
  <img alt="Riverpod" src="https://img.shields.io/badge/State-Riverpod%203.3.2-167D9A" />
  <img alt="Drift SQLite" src="https://img.shields.io/badge/Storage-Drift%20%2B%20SQLite-003B57" />
  <img alt="Offline-first" src="https://img.shields.io/badge/Workflows-Offline--first-2E7D32" />
  <img alt="English and Urdu" src="https://img.shields.io/badge/Language-English%20%26%20Urdu-8A2BE2" />
</p>

## Live Web Demo

Try Karobar360 instantly in your browser — no installation required:

[![Live Web Demo](https://img.shields.io/badge/Live%20Demo-Karobar360-blue?logo=githubpages&logoColor=white)](https://waqashaider512.github.io/Karobar360/)

**Demo URL:** https://waqashaider512.github.io/Karobar360/

The web demo runs the full offline-first app in your browser using `sqlite3.wasm`. Data is stored in browser-local IndexedDB and persists across reloads. Export your data anytime using the encrypted `.k360vault` backup from Settings &gt; Backup & Data Safety.


Karobar360 is an offline-first Flutter business and accounting app for shops, wholesalers, and service businesses. It keeps business profiles and day-to-day records in local Drift/SQLite databases, with no hosted backend or account required for core workflows. Network access is only needed when you choose an external action such as opening a WhatsApp reminder.

Tailor the app to a trade, manage cash and credit at the counter, keep an auditable financial history, and print or share branded receipts—all from one bilingual workspace.

## Core features

### Offline, isolated business profiles

- Create and switch between local businesses. Each non-default profile uses its own named local database; the profile registry is also stored locally.
- Keep products, inventory, purchases, sales, customer and supplier ledgers, and accounting records on the device.
- Continue using core workflows without an internet connection. Data leaves the device only when you explicitly export or share it.

### Three-card adaptive business customizer

Use three setup cards for shop identity, live branding, and trade-specific billing preferences for wholesale and retail, mobile repair, garments, hardware, jewellery, salons and clinics, pharmacy, or another trade.

- Add custom brands, units, bill tags, and up to two extra bill fields (such as IMEI, size, carat, or batch).
- Enable service billing without stock movements.
- Choose English or Urdu, a brand color, logo, and optional stamp.

### Quick cash POS and credit/Udhaar ledger

- Record walk-in sales with Quick Cash Sale or manage orders and customer invoices.
- Track customer Udhaar and supplier balances in the local ledgers.
- Find accounts using local display codes such as `C-1001` (customer) and `S-2001` (supplier).
- Set invoice due dates, review due reminders, and start a phone call or pre-filled WhatsApp reminder with one tap.

### VIP PDF receipts

- Create VIP A4 invoices and 80 mm thermal receipts for printing or sharing.
- Include business branding, customer and item details, tags, custom fields, totals, and a date-marked verification stamp (with optional uploaded stamp artwork).
- Generate Urdu PDFs offline using the bundled `NotoNaskhArabic` font.

### Financial integrity, access, and recovery

- Store money as integer paisa (100 paisa per rupee) and quantities as scaled integers.
- Record financial events in local double-entry journals and audit events; correct eligible posted transactions with a linked, one-tap reversal/undo instead of erasing history.
- Protect a business profile with an optional four-digit owner security PIN.
- Export and restore `.k360backup` or password-encrypted `.k360vault` files with SHA-256 / HMAC-SHA256 integrity verification.
- Create rolling daily safety backups on native platforms, retaining the latest five. Local file backup and restore are not available in the web app.

### Inclusive daily experience

- Use the interface in English or Urdu.
- Show or hide the optional Hijri calendar date and daily Barkat inspirational card from business preferences.

## Screenshots

Product screenshots are not currently in the repository. Add captures to `docs/screenshots/` at the paths below to populate this gallery.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/dashboard.png" alt="Karobar360 dashboard" width="100%" />
      <br /><strong>Business dashboard</strong><br />A daily overview of business activity and account follow-ups.
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/sales-pos.png" alt="Karobar360 Quick Cash POS" width="100%" />
      <br /><strong>Quick Cash POS</strong><br />A focused counter flow for recording walk-in sales.
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/pdf-receipt.png" alt="Karobar360 PDF receipt" width="100%" />
      <br /><strong>Branded PDF receipt</strong><br />A4 invoice and 80 mm thermal receipt layouts.
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/udhaar-alerts.png" alt="Karobar360 Udhaar due alerts" width="100%" />
      <br /><strong>Udhaar and due-date alerts</strong><br />Customer balances, due dates, and follow-up actions.
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/settings-customizer.png" alt="Karobar360 business customizer" width="100%" />
      <br /><strong>Business customizer</strong><br />Personalize branding, units, tags, and service billing.
    </td>
    <td width="50%"></td>
  </tr>
</table>

## Technology and financial integrity

| Area | Implementation |
| --- | --- |
| Application | Flutter, Dart SDK `^3.9.2` |
| State management | Riverpod `^3.3.2` |
| Local persistence | Drift `2.28.1`, `drift_flutter` `0.2.4`, SQLite, and versioned schema migrations |
| Web database runtime | Bundled `sqlite3.wasm` and `drift_worker.js` |
| Money and quantities | Integer paisa and scaled integer quantities to avoid floating-point rounding in posted totals |
| Accounting | Transactional local repositories, double-entry journal records, linked reversals, and audit events |
| PDFs | `pdf` `^3.12.0`, `printing` `^5.14.3`, and bundled `NotoNaskhArabic` font |
| Backup verification | `crypto` `^3.0.6` SHA-256 checksums |
| Files, sharing, and reminders | `file_selector` `^1.1.0`, `share_plus` `^12.0.2`, and `url_launcher` `^6.3.2` |

```text
Flutter screens
    ↓
Riverpod providers
    ↓
Feature repositories
    ↓
Drift ── SQLite (local business data)
```

### Repository layout

```text
frontend/
  assets/
    branding/            Launcher icon artwork
    fonts/               Bundled NotoNaskhArabic font
  lib/
    app/                 App startup and responsive navigation
    core/
      backup/            Local backup and restore
      business/          Business customization preferences
      database/          Drift schema, migrations, and providers
      security/          Local workspace PIN
    features/            Sales, products, stock, customers, suppliers,
                         purchases, payments, and settings
    shared/widgets/      Reusable identity, reminders, and setup widgets
  test/                  Focused Flutter tests
  android/ ios/ web/ windows/
docs/
  screenshots/           Product screenshot gallery assets
```

## Getting started

Install Flutter with Dart `^3.9.2` and the platform tools for your target. Run commands from `frontend/`:

```powershell
cd frontend
flutter pub get
```

### Run locally

```powershell
# Windows desktop (Visual Studio with Desktop development with C++ required)
flutter run -d windows

# Web in Chrome
flutter run -d chrome

# Android: connect a device or start an emulator
flutter devices
flutter run -d <device-id>
```

### Build releases

```powershell
# Web
flutter build web --release

# Android APK (Android SDK required)
flutter build apk --release

# Windows desktop (Visual Studio C++ workload and Windows SDK required)
flutter build windows --release
```

Build outputs are written under `frontend/build/` and should not be committed. iOS builds require macOS and Xcode.

### Run tests

```powershell
flutter test
```

## Releases

Downloadable release binaries are built from `main` and published as GitHub Releases. Check the [Releases page](https://github.com/Waqashaider512/Karobar360/releases) for the latest assets.

| Platform | Asset | Notes |
| --- | --- | --- |
| Windows (x64) | `Karobar360-Windows-x64.zip` | Portable release build, no installer required |
| Android | `Karobar360-Android.apk` | Requires Android 7.0+ |

Binaries are not committed to the repository. Build locally from `frontend/`:

```powershell
# Windows desktop
flutter build windows --release

# Android APK
flutter build apk --release
```

## Author and public beta feedback

**Malik Waqas Haider** · Software Engineering, SZABIST Islamabad<br />
GitHub: [@Waqashaider512](https://github.com/Waqashaider512)

For beta feedback, bug reports, or feature ideas:

## Project documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Database design](docs/DATABASE_DESIGN.md)
- [Accounting rules](docs/ACCOUNTING_RULES.md)
- [Security and backup policy](docs/SECURITY_AND_BACKUP_POLICY.md)
- [Software requirements](docs/SRS.md)
- [Product roadmap](PRODUCT_ROADMAP.md)
- [Release plan](RELEASE_PLAN.md)
