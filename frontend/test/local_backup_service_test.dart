import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/backup/local_backup_service.dart';
import 'package:saeed_traders/core/database/local_database.dart';

void main() {
  late Directory directory;
  late File databaseFile;
  late LocalDatabase database;
  var databaseClosed = false;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('k360-backup-test-');
    databaseFile = File('${directory.path}${Platform.pathSeparator}test.sqlite');
    database = LocalDatabase(NativeDatabase(databaseFile));
    databaseClosed = false;
  });

  tearDown(() async {
    if (!databaseClosed) await database.close();
    await directory.delete(recursive: true);
  });

  test('restores a valid checksum-verified database snapshot', () async {
    await database
        .update(database.localBusinessProfile)
        .write(const LocalBusinessProfileCompanion(name: Value('Before')));
    final service = LocalBackupService(database);
    final backupPath = await service.createExportBackup();

    try {
      await database
          .update(database.localBusinessProfile)
          .write(const LocalBusinessProfileCompanion(name: Value('After')));
      await service.restoreBackup(backupPath);
      databaseClosed = true;

      final restored = LocalDatabase(NativeDatabase(databaseFile));
      try {
        final profile = await restored.select(restored.localBusinessProfile).getSingle();
        expect(profile.name, 'Before');
      } finally {
        await restored.close();
      }
    } finally {
      await service.disposeExportBackup(backupPath);
    }
  });

  test('rejects a modified backup without closing the active database', () async {
    final service = LocalBackupService(database);
    final backupPath = await service.createExportBackup();
    final backup = File(backupPath);

    try {
      final bytes = await backup.readAsBytes();
      bytes[bytes.length - 1] ^= 0x01;
      await backup.writeAsBytes(bytes, flush: true);

      await expectLater(service.restoreBackup(backupPath), throwsA(isA<FormatException>()));
      final profiles = await database.select(database.localBusinessProfile).get();
      expect(profiles, hasLength(1));
    } finally {
      await service.disposeExportBackup(backupPath);
    }
  });
}
