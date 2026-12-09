# Karobar360

Karobar360 is a local-first business management product for desktop and mobile, designed to operate without an account, network connection or hosted service. The Flutter app preserves the Saeed Traders workflow and stores product, inventory, purchase, sales, party-ledger and financial records locally in Drift/SQLite (FR-03–FR-16).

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

There is no backend, online sign-in, email verification, remote synchronization or payment service in this product. Local financial records stay on the device and are not represented as server-validated. Backups and exports must be user-controlled and recoverable before commercial release. Never commit credentials, customer/business records, database files, backup archives, signing keys or build output. CI validates source; it does not deploy or provision paid services.
