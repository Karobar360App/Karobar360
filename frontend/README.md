# Karobar360 Flutter client

## Run

Run the client from this directory; no server or network connection is required:

```powershell
flutter pub get
flutter run -d chrome
```

Business, inventory and financial data are stored locally in Drift/SQLite. The app has no online login, email-verification, backend, or synchronization requirement. No local records are uploaded. Preserve existing database files and use documented, verified export/backup procedures when they are implemented.

## Local reminders and daily ayah

Unpaid sales invoices and purchase receipts can store an optional due date. The additive Drift migration leaves existing balances and records intact. Dashboard reminders use the local ledger and saved contact details; calling or opening a pre-filled WhatsApp reminder is an explicit action and hands off to the device's external app. The daily Quranic ayah collection is built into the app and changes by local calendar day without requiring a network connection.
