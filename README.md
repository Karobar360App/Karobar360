# Karobar360 — Offline-First Enterprise Shop & Ledger OS

**The complete, final worldwide release for shops: sell, give credit, take payments, manage stock and close the day's cash — all offline, on Windows, Android and Web.**

Karobar360 runs a whole shop counter with no internet. It needs no account, no server and no monthly fee. A shopkeeper opens it and starts work in minutes. The data stays on the device, stays fast with millions of records, and stays safe with encrypted backup.

<p align="center">
  <b>Flutter</b> · <b>Drift SQLite (WAL)</b> · <b>100% Offline-First</b> · <b>Obsidian & Emerald Dark UI</b> · <b>Multi-Currency</b> · <b>English / اردو / हिन्दी</b>
</p>

---

## 1. Architecture & 100-Year Data Engine

- **100% offline-first Flutter app** — one codebase for **Windows, Android and Web PWA**.
- **Drift over SQLite in WAL mode** — fast reads and writes under heavy daily use, and safe recovery after a power cut mid-entry.
- **29 composite indexes** — dashboard totals, credit balances, low-stock lists and audit queries stay instant at scale.
- **Keyset pagination (`LIMIT 50`)** — long lists load in small pages, so memory stays low and scrolling stays smooth.
- **Built for 10,000,000+ records and 100-year durability** — append-first ledger design, indexed date and balance queries, and encrypted `.k360vault` backup/restore so a shop's history survives device changes for decades.
- **Zero server dependency** — the full POS, ledger and reports work with no internet, no signal and no subscription.

## 2. Executive Obsidian & Emerald Dark UI

- **High-contrast Obsidian and emerald dark theme** with **instant Red / Green / Amber financial signals**: red means money out or still due, green means money in or profit, and amber means a warning such as low stock or an overdue balance. A cashier reads the day's position at a glance.
- **Zero nested screens** — no "screen-into-screen" maze. Every task opens in place.
- **1-click instant modals** — quick actions open the exact dialog at once, with no page jump and no second click. Primary inputs use `autofocus`, and `Enter` submits simple forms.
- **Global Privacy Eye toggle** — hide amounts on screen with one tap when a customer is standing at the counter.
- **Crisp 1px borders (`#1E293B`)** instead of heavy blurred shadows, so screens repaint fast on low-end devices.

## 3. Global Multi-Region & Simplicity Engine

### Simple Mode (default — 6 clean screens) vs. Full Pro Mode (10 screens)

| Simple Mode (default) | Full Pro Mode (adds) |
|---|---|
| Dashboard | Purchases |
| POS Counter | Suppliers |
| Credit Ledger | Audit Log |
| Payments In | Advanced settings |
| Stock & Items | |
| Reports & Settings | |

Simple Mode is the default for non-technical shopkeepers. One switch — **Show All Pro Tools (Suppliers, Purchases, Audit Log)** — expands the same app to all 10 independent screens. The data never changes; only the tools on show change.

### Multi-currency support

8 currencies are built in, and every amount, quick chip and PDF bill uses the shop's active currency:

`PKR (Rs)` · `INR (₹)` · `BDT (৳)` · `AED` · `SAR` · `USD ($)` · `GBP (£)` · `EUR (€)`

### Strict pure language separation

Three pure modes with **zero mixed-language text**:

- **Pure English**
- **Pure Urdu (اردو)**
- **Pure Hindi (हिन्दी)**

### First-day start in minutes

- **3-Step First-Day Quick Start card** on the Dashboard for a new shop with zero bills.
- **1-tap Sample Store demo** — tap `Try Sample Store` and sample items appear instantly, so the shopkeeper can practise before touching real stock.
- **2-field ultra-fast forms** — Add Customer asks only for name and phone. Add Item asks only for name, sale price and opening stock. Everything else sits in a collapsed **More Details (Optional)** section.
- **Quick amount chips** — `Exact`, `+100`, `+500`, `+1000`, `+5000` for fast payment entry in any currency.

## 4. Universal Business Auto-Adapt Engine

One app adapts to the trade. Pick the shop type at setup and Karobar360 applies tailored icons, units and a starter catalog:

- **Kiryana / General Store**
- **Mobile & Electronics** (serial / IMEI aware)
- **Pharmacy / Medical** (expiry aware)
- **Garments / Footwear**
- **Hardware / Building Materials**
- **Wholesale / Distribution**
- **Custom shop**

## 5. Split-Screen Visual POS Counter

- **Visual product tiles** on one side, the live bill on the other.
- **Phonetic / fuzzy search** — type the product name as you speak it (Roman Urdu/Hindi friendly) and find it.
- **Camera / USB barcode trigger** — scan or type a barcode to add the item.
- **Retail vs. Wholesale (Holsale) 1-tap pricing switch** — one tap changes every price on the bill, with a `PACK` chip for pack sizes.
- **Bulk-to-loose unit conversion** — buy by the carton, sell by the piece, with automatic stock maths.
- **Hold / Park Bill Queue** — park a bill, serve the next customer, resume instantly.
- **Split Payments & Partial Credit** — one bill can be part cash, part digital (`Digital / UPI / QR Pay`) and part credit.
- **1-tap Return / Exchange** — reverse a sale cleanly, with the reason recorded.
- **Inline custom item entry** — add an unlisted item straight from the bill without leaving the counter.

## 6. Red / Green Credit Ledger & Customer Hub

- **Credit limit guard** — the counter warns before a customer passes the limit you set.
- **Overdue filters** — see only the balances that are past due.
- **1-tap customer contact** — **Direct Call (`tel:`)**, **SMS (`sms:`)**, and **WhatsApp Balance Reminders (`wa.me`)**, all from the customer card.
- **Red / Green balances** — red is still due, green is settled. The day's credit position is readable at a glance.

## 7. Smart Offline Stock & Profit Doctor

- **Run-out forecast** — the app estimates how many days of stock remain per item.
- **45-day dead-stock alert** — items that have not sold for 45 days are flagged so cash stops sitting on shelves.
- **Expiry Date & Serial/IMEI tracking** — batch expiry alerts for pharmacy and food shops, serial capture for electronics.
- **Nightly Cash Drawer Closing** — opening cash, payments in, expenses out, expected cash vs. counted cash.
- **Shop expenses** — record daily kharcha against the same day's cash.
- **1-tap Low-Stock Auto Purchase Order** — generate the order slip and send it by **WhatsApp** or save it as **PDF**.

## 8. Official Stamped PDFs, QR Verification & Security

- **A4 Stamped Invoices + 80mm Thermal Receipts** — print-ready thermal bills for the counter and formal A4 bills with the **Official Shop Stamp**, a scannable **Bill QR code**, and the **Shop Payment QR (`RAAST / UPI / QR Pay`)** for the customer to scan and pay.
- **Global `Ctrl+K` Command Spotlight** — press `Ctrl+K` and jump to any screen, action or customer instantly.
- **Owner vs. Cashier Counter Mode** — the owner PIN unlocks everything; cashiers see only their counter screens.
- **Tamper-evident Audit Log** — every price edit, discount, void and return is recorded with who did it and when.
- **Manual-only PIN lock** — the app locks when the user locks it. There are no unexpected auto-locks during work.
- **1-Click `.k360vault` Encrypted Backup & Restore** — export the full shop database into a password-protected vault file and restore it on a new device in minutes.

---

## Setup, Build & Run

Prerequisites: the [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable). For Android you also need the Android SDK. For Windows desktop you need Visual Studio with the C++ workload.

```bash
cd frontend
flutter pub get
```

### Windows

```bash
flutter run -d windows
flutter build windows --release
```

### Android

```bash
flutter devices                     # note your device id
flutter run -d <device-id>
flutter build apk --release
```

### Web PWA

```bash
flutter run -d chrome
flutter build web --release         # output in build/web — serve over HTTPS for PWA install
```

### Checks before you ship

```bash
flutter analyze
flutter test
```

Expected result: `No issues found!` and all tests passed.

---

## First Five Minutes

1. Open the app → **Shop Setup**: shop name, shop type, currency and language.
2. On the Dashboard Quick Start card, tap **Try Sample Store** to load sample items.
3. Add a real item from **Stock & Items** (name, sale price, opening stock — the rest is optional).
4. Make a cash bill, a credit sale, or a split payment from **POS Counter**.
5. Receive a payment from **Payments In**, then finish the day with **Daily Cash Closing**.

---

## Why Karobar360

Most shop software needs internet, a subscription and training. Karobar360 needs none of them. It is built for the real counter: power cuts, no signal, a queue of customers, and a shopkeeper who wants the day's cash position in one glance. Offline-first is not a feature here — it is the architecture.

---

*Karobar360 — the offline-first enterprise shop & ledger OS for the whole world.*
