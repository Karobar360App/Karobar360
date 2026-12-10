import '../database/local_database.dart';
import 'local_backup_service_stub.dart'
    if (dart.library.io) 'local_backup_service_io.dart'
    as platform;

class LocalBackupService {
  LocalBackupService(LocalDatabase database)
    : _database = database,
      _implementation = platform.LocalBackupImplementation(database);

  final LocalDatabase _database;
  final platform.LocalBackupImplementation _implementation;

  Future<DateTime?> getLastBackupTime() => _implementation.getLastBackupTime();

  Future<bool> createDailySafetyBackup() async {
    final created = await _implementation.createDailySafetyBackup();
    if (created) await _recordBackupEvent('Daily safety backup created');
    return created;
  }

  Future<String> createExportBackup() async {
    final path = await _implementation.createExportBackup();
    try {
      await _recordBackupEvent('Backup exported');
      return path;
    } catch (_) {
      await _implementation.disposeExportBackup(path);
      rethrow;
    }
  }

  /// Exports a VACUUMed snapshot of the local database into a
  /// password-encrypted AES-256 / HMAC-SHA256 authenticated `.k360vault`
  /// file. The file is unreadable and unmodifiable without the owner's
  /// password, even if the device or file is stolen.
  Future<String> createEncryptedExportBackup(String password) async {
    final path = await _implementation.createEncryptedExportBackup(password);
    try {
      await _recordBackupEvent('Encrypted backup exported');
      return path;
    } catch (_) {
      await _implementation.disposeExportBackup(path);
      rethrow;
    }
  }

  Future<void> disposeExportBackup(String backupPath) =>
      _implementation.disposeExportBackup(backupPath);

  Future<void> restoreBackup(String backupPath) =>
      _implementation.restoreBackup(backupPath);

  /// Restores a password-encrypted `.k360vault` backup onto this device,
  /// replacing the live local database after verifying the password and the
  /// vault authentication tag.
  Future<void> restoreEncryptedBackup(
    String backupPath,
    String password,
  ) =>
      _implementation.restoreEncryptedBackup(backupPath, password);

  Future<void> _recordBackupEvent(String description) async {
    await _database
        .into(_database.auditEvents)
        .insert(
          AuditEventsCompanion.insert(
            id: 'backup-${DateTime.now().microsecondsSinceEpoch}',
            entityType: 'backup',
            entityId: description,
            action: 'created',
            occurredAt: DateTime.now().toUtc(),
          ),
        );
  }
}
