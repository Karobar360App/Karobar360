# Karobar360 Flutter app

This directory contains the Flutter application. See the [root README](../README.md) for product features, architecture, screenshots, platform build instructions, and beta feedback links.

## Requirements

- Flutter SDK with Dart matching the package constraint `^3.9.2`
- Android SDK for Android builds
- Visual Studio with the **Desktop development with C++** workload for Windows desktop builds
- macOS and Xcode for iOS builds

## Install and run

Run these commands from `frontend/`:

```powershell
flutter pub get
flutter run -d windows
```

For web, use `flutter run -d chrome`. For Android, connect a device or launch an emulator, then run `flutter devices` and `flutter run -d <device-id>`.

## Build

```powershell
flutter build apk --release
flutter build windows --release
flutter build web --release
```

Build artifacts are written beneath `build/`; do not commit generated output.

## Local data and tests

Business profiles and operational data use Drift/SQLite on the device. Core workflows do not require a network connection. The web target uses the bundled `web/sqlite3.wasm` and `web/drift_worker.js`; local backup and restore are supported on native platforms, not in the web app.

Run the Flutter tests from this directory with:

```powershell
flutter test
```
