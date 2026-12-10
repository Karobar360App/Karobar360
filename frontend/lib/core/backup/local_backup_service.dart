import '../database/local_database.dart';
import 'local_backup_service_stub.dart'
    if (dart.library.io) 'local_backup_service_io.dart' as platform;

class LocalBackupService {
  LocalBackupService(LocalDatabase database)
    : _implementation = platform.LocalBackupImplementation(database);

  final platform.LocalBackupImplementation _implementation;

  Future<DateTime?> getLastBackupTime() =>
      _implementation.getLastBackupTime();

  Future<void> createDailySafetyBackup() =>
      _implementation.createDailySafetyBackup();

  Future<String> createExportBackup() =>
      _implementation.createExportBackup();

  Future<void> disposeExportBackup(String backupPath) =>
      _implementation.disposeExportBackup(backupPath);

  Future<void> restoreBackup(String backupPath) =>
      _implementation.restoreBackup(backupPath);
}
