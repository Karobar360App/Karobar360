import '../database/local_database.dart';

class LocalBackupImplementation {
  LocalBackupImplementation(LocalDatabase database);

  Future<DateTime?> getLastBackupTime() => Future.error(_unsupportedOperation);

  Future<bool> createDailySafetyBackup() => Future.error(_unsupportedOperation);

  Future<String> createExportBackup() => Future.error(_unsupportedOperation);

  Future<String> createEncryptedExportBackup(String password) =>
      Future.error(_unsupportedOperation);

  Future<void> disposeExportBackup(String backupPath) =>
      Future.error(_unsupportedOperation);

  Future<void> restoreBackup(String backupPath) =>
      Future.error(_unsupportedOperation);

  Future<void> restoreEncryptedBackup(String backupPath, String password) =>
      Future.error(_unsupportedOperation);

  UnsupportedError get _unsupportedOperation => UnsupportedError(
    'Local SQLite backups are not available in the web app.',
  );
}
