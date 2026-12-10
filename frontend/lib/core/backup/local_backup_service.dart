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

  Future<void> createDailySafetyBackup() async {
    final created = await _implementation.createDailySafetyBackup();
    if (created) await _recordBackupEvent('Daily safety backup created');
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

  Future<void> disposeExportBackup(String backupPath) =>
      _implementation.disposeExportBackup(backupPath);

  Future<void> restoreBackup(String backupPath) =>
      _implementation.restoreBackup(backupPath);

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
