# Karobar360 — Offline-First Enterprise POS & Credit Ledger OS

**A complete business operating system for small and growing shops: sales, credit ledger, payments, stock, purchases, reports and secure backups — fully offline, on any device.**

Karobar360 runs a whole shop counter without internet. It records every cash bill, credit sale, supplier purchase and payment on the device itself. Data stays fast and safe for years, even with millions of records. A shopkeeper needs no account, no server and no monthly fee to start.

<p align="center">
  <b>Flutter</b> · <b>Drift SQLite (WAL)</b> · <b>Offline-First</b> · <b>Obsidian Dark UI</b> · <b>Multi-Currency</b> · <b>Multi-Language</b>
</p>

---

## Highlights

### Built for 10M+ records and 100-year durability

- **Drift SQLite in WAL mode** — fast reads/writes under heavy daily use, safe recovery after a power cut mid-entry.
- **29 composite indexes** — dashboard totals, credit balances, low-stock lists and audit queries stay instant at scale.
- **Designed for 10M+ records** and long-term data durability: append-first ledger design, indexed date/balance queries, and encrypted `.k360vault` backup/restore so a shop's history survives device changes.
- **Zero server dependency** — the app works in a shop with no internet, no signal and no subscription.

### Executive Obsidian Dark UI

- **Obsidian dark theme** with crisp `1px` borders (`#1E293B`) and surgical **Red / Green financial signals**: red means money out or due, green means money in or profit. A cashier reads the day's position at a glance.
- **Simple Mode (default)** — six screens only: `Dashboard`, `POS Counter`, `Credit Ledger`, `Payments In`, `Stock & Items`, `Reports & Settings`. Built for non-technical shopkeepers.
- **Pro Mode** — one switch (`Show All Pro Tools`) expands to all 10 modules: Suppliers, Purchases, Audit Log, and full settings. Same data, more power when needed.
- **Keyboard-first speed** — `autofocus` on primary inputs, `Enter` to save, `Ctrl+K` Spotlight command search to jump anywhere instantly.

### Global: currencies and languages

- **8 currencies** built in: `PKR (Rs)`, `INR (₹)`, `BDT (৳)`, `AED (AED)`, `SAR (SAR)`, `USD ($)`, `GBP (£)`, `EUR (€)` — every amount, chip and PDF bill uses the shop's active currency.
- **3 languages**: pure **English**, pure **Urdu (اردو)** and pure **Hindi (हिन्दी)** — kept strictly separate, never mixed.
- **Quick amount chips** (`Exact`, `+100`, `+500`, `+1000`, `+5000`) for fast payment entry on any currency.

### Counter-grade POS

- **Split-Screen Visual POS Counter** — product grid on one side, live bill on the other; retail/wholesale price toggle, pack-size chips, barcode entry (USB/manual scan dialog) and phonetic product search (type as you speak it).
- **Hold / Park Bill Queue** — park a bill, serve the next customer, resume instantly. No lost sale, no queue frustration.
- **Split Payments & Partial Credit** — one bill can be paid in cash + digital (`Digital / UPI / QR Pay`), part cash and part credit, with on-screen payment QR for the customer to scan.
- **80mm Thermal & A4 Stamped QR PDFs** — print-ready thermal receipts and formal A4 bills with shop stamp details and payment QR, shared via WhatsApp or saved as PDF.
- **Expiry & Serial tracking** — batch expiry alerts and serial-number capture for electronics and pharma shops.
- **Cashier Anti-Theft Audit Log** — every price edit, discount, void and return is recorded with who/when, so owners see exactly what happened at the counter.
- **Daily Cash Closing (Galla)** — one-tap end-of-day cash count: opening cash, payments in, expenses out, expected cash vs counted cash.

### Security and backups

- **`.k360vault` encrypted backup** — export the full shop database into a password-protected vault file; restore on a new device in minutes.
- **PIN lock & cashier mode** — owner PIN with per-cashier unlocking; cashiers see only their counter screens.
- **Audit trail** — deletions, edits and returns never disappear silently.

---

## Screens (Simple Mode)

| Screen | What it does |
|---|---|
| Dashboard | Today's cash, credit due, sales chart, low-stock alerts, 3-Step Quick Start for new shops |
| POS Counter | Visual grid + live bill, hold bills, split payments, QR pay |
| Credit Ledger | Customer khata: credit sales, payments in, running balance |
| Payments In | Receive payments from customers and pay suppliers |
| Stock & Items | Items, sale/wholesale prices, stock in/out, expiry, low-stock order slip |
| Reports & Settings | Daily closing, profit reports, shop profile, currency & language |

**Pro Mode adds:** Suppliers, Purchases, full Audit Log, and advanced settings.

---

## Tech Stack

| Layer | Choice |
|---|---|
| UI | Flutter (Material 3), Riverpod state, Obsidian dark theme |
| Database | Drift over SQLite, WAL mode, 29 composite indexes |
| PDF | `pdf` package — 80mm thermal + A4 stamped bills with QR |
| QR | On-screen payment QR (`qr` package), scan-to-pay badge |
| Search | Phonetic matching for Roman Urdu/Hindi product names |
| Backup | AES-encrypted `.k360vault` export/import |
| Platforms | Windows desktop, Android, Web (PWA) |

---

## Run It

Prerequisites: [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable), and for Android the Android SDK; for Windows desktop, Visual Studio with the C++ workload.

```bash
cd frontend
flutter pub get
```

**Windows (desktop app):**

```bash
flutter run -d windows
# Release build:
flutter build windows --release
```

**Android:**

```bash
flutter run -d <device-id>        # or: flutter devices
flutter build apk --release
```

**Web PWA:**

```bash
flutter run -d chrome
flutter build web --release       # output in build/web — serve over HTTPS for PWA install
```

**Checks before you ship:**

```bash
flutter analyze
flutter test
```

Expected: `No issues found!` and all tests passed.

---

## First Five Minutes

1. Open the app → **Shop Setup**: shop name, currency, language.
2. Tap **Try Sample Store** on the Dashboard Quick Start card — sample items appear instantly.
3. Add a real item from **Stock & Items** (name, sale price, opening stock — everything else optional).
4. Make a cash bill or a credit sale from **POS Counter**.
5. Receive a payment from **Payments In**, then check **Daily Cash Closing**.

---

## Why Karobar360

Most shop software needs internet, a subscription and training. Karobar360 needs none of them. It is built for the real counter: power cuts, no signal, a queue of customers and a shopkeeper who wants the day's cash position in one glance. Offline-first is not a feature here — it is the architecture.

---

*Karobar360 — your shop's complete offline business OS.*
