# SAEED TRADERS

Offline-first wholesale business management foundation for Windows, Android, iOS and Web.

This repository currently contains **Phase 01: Project Foundation**. The Flutter application shell is bilingual and responsive. Sales, purchases, customer records, stock, accounting, synchronization, reports and other business features are not implemented yet; empty screens are intentional and contain no sample financial data.

## Run the Flutter application

From the repository root:

```powershell
cd frontend
flutter pub get
flutter run -d chrome
```

The Windows desktop runner needs Visual Studio with the **Desktop development with C++** workload. After installing that workload, run `flutter run -d windows`. For Android, connect a device with USB debugging enabled or start an emulator in Android Studio, then run `flutter devices` and use its ID with `flutter run -d <device-id>`. iOS builds require macOS and Xcode.

## Project documentation

- [Complete SRS](docs/SRS.md)
- [Master project specification](docs/PROJECT_MASTER_SPEC.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Database design proposal](docs/DATABASE_DESIGN.md)
- [API design proposal](docs/API_DOCUMENTATION.md)
- [Accounting rules proposal](docs/ACCOUNTING_RULES.md)
- [Security and backup policy](docs/SECURITY_AND_BACKUP_POLICY.md)
- [Development status](docs/DEVELOPMENT_STATUS.md)

Never place production passwords, business records, database files or backups in this repository. Use `.env.example` for names and placeholders only.
