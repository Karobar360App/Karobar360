# Karobar360

Karobar360 is an offline-first business management platform in development. The current Flutter app preserves the Saeed Traders workflow and has locally persisted product, inventory, purchase, sales, party-ledger and financial modules (FR-03–FR-16). Local financial postings are provisional and marked `pending_server_validation`; there is no authoritative hosted backend or production authentication yet.

## Run the app

```powershell
cd frontend
flutter pub get
flutter run -d chrome
```

The Windows desktop runner needs Visual Studio with the **Desktop development with C++** workload. Android needs an Android SDK/device. iOS builds require macOS and Xcode.

## Product and engineering documents

- [Software requirements (SRS v3.0)](docs/SRS.md)
- [Product roadmap](PRODUCT_ROADMAP.md)
- [Commercial strategy](COMMERCIAL_STRATEGY.md)
- [Release plan](RELEASE_PLAN.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Database design](docs/DATABASE_DESIGN.md)
- [API design](docs/API_DOCUMENTATION.md)
- [Accounting rules](docs/ACCOUNTING_RULES.md)
- [Security and backup policy](docs/SECURITY_AND_BACKUP_POLICY.md)
- [SRS coverage and verification evidence](docs/SRS_COVERAGE.md)
- [Development status](docs/DEVELOPMENT_STATUS.md)

No live authentication, hosted synchronization, AI service, payment processor, subscription billing, or production backup service is configured. Never commit credentials, customer/business records, database files, backup archives, signing keys or build output. CI is limited to source validation and tests; it does not deploy or provision paid services.
