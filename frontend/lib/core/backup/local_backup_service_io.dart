import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import '../database/local_database.dart';
import '../security/vault_crypto.dart';

class LocalBackupImplementation {
  LocalBackupImplementation(this.database);

  static const _headerPrefix = 'K360BACKUP\n1\n';
  static const _backupExtension = '.k360backup';
  static const _vaultExtension = '.k360vault';
  static const _dailyPrefix = 'safety-';
  static const _retainedDailyBackups = 5;

  final LocalDatabase database;

  Future<DateTime?> getLastBackupTime() async {
    final directory = await _backupDirectory();
    final marker = File(
      '${directory.path}${Platform.pathSeparator}last-backup',
    );
    if (!await marker.exists()) return null;
    final value = DateTime.tryParse(await marker.readAsString());
    if (value == null) {
      throw const FormatException('The local backup timestamp is invalid.');
    }
    return value;
  }

  Future<bool> createDailySafetyBackup() async {
    _ensureNativePlatform();
    final directory = await _backupDirectory();
    await directory.create(recursive: true);
    final today = DateTime.now().toUtc();
    final date = _dateKey(today);
    final dailyFile = File(
      '${directory.path}${Platform.pathSeparator}$_dailyPrefix$date$_backupExtension',
    );
    if (await dailyFile.exists()) {
      final marker = File(
        '${directory.path}${Platform.pathSeparator}last-backup',
      );
      if (!await marker.exists()) {
        await _writeLastBackupTime(directory, await dailyFile.lastModified());
      }
      await _pruneDailyBackups(directory);
      return false;
    }

    final pending = File(
      '${dailyFile.path}.pending-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await _writeBackup(pending);
      await pending.rename(dailyFile.path);
    } finally {
      if (await pending.exists()) await pending.delete();
    }
    await _writeLastBackupTime(directory, today);
    await _pruneDailyBackups(directory);
    return true;
  }

  Future<String> createExportBackup() async {
    _ensureNativePlatform();
    final directory = await Directory.systemTemp.createTemp('k360-backup-');
    final file = File(
      '${directory.path}${Platform.pathSeparator}karobar360$_backupExtension',
    );
    try {
      await _writeBackup(file);
      await _writeLastBackupTime(
        await _backupDirectory(),
        DateTime.now().toUtc(),
      );
      return file.path;
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<String> createEncryptedExportBackup(String password) async {
    _ensureNativePlatform();
    final directory = await Directory.systemTemp.createTemp('k360-vault-');
    final snapshot = File(
      '${directory.path}${Platform.pathSeparator}vault-snapshot-${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    final vault = File(
      '${directory.path}${Platform.pathSeparator}karobar360$_vaultExtension',
    );
    try {
      final path = snapshot.path.replaceAll("'", "''");
      await database.customStatement("VACUUM INTO '$path'");
      final plaintext = await snapshot.readAsBytes();
      final sealed = await VaultCrypto.encryptVaultAsync(plaintext, password);
      await vault.writeAsBytes(sealed, flush: true);
      await _writeLastBackupTime(
        await _backupDirectory(),
        DateTime.now().toUtc(),
      );
      return vault.path;
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    } finally {
      if (await snapshot.exists()) await snapshot.delete();
    }
  }

  Future<void> disposeExportBackup(String backupPath) async {
    final backup = File(backupPath);
    if (await backup.parent.exists()) {
      await backup.parent.delete(recursive: true);
    }
  }

  Future<void> restoreBackup(String backupPath) async {
    _ensureNativePlatform();
    final backup = File(backupPath);
    if (!await backup.exists()) {
      throw const FormatException('The selected backup file does not exist.');
    }
    final databasePath = await _databasePath();
    final directory = File(databasePath).parent;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staged = File(
      '${directory.path}${Platform.pathSeparator}restore-$stamp.sqlite',
    );
    final live = File(databasePath);

    try {
      await directory.create(recursive: true);
      await _extractAndVerify(backup, staged);
      await _validateDatabase(staged);
      await _replaceLiveDatabase(staged, live);
    } finally {
      if (await staged.exists()) await staged.delete();
    }
  }

  Future<void> restoreEncryptedBackup(
    String backupPath,
    String password,
  ) async {
    _ensureNativePlatform();
    final backup = File(backupPath);
    if (!await backup.exists()) {
      throw const FormatException('The selected backup file does not exist.');
    }
    final databasePath = await _databasePath();
    final directory = File(databasePath).parent;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staged = File(
      '${directory.path}${Platform.pathSeparator}restore-$stamp.sqlite',
    );
    final live = File(databasePath);

    try {
      await directory.create(recursive: true);
      final vaultBytes = await backup.readAsBytes();
      final plaintext = await VaultCrypto.decryptVaultAsync(
        vaultBytes,
        password,
      );
      await staged.writeAsBytes(plaintext, flush: true);
      await _validateDatabase(staged);
      await _replaceLiveDatabase(staged, live);
    } finally {
      if (await staged.exists()) await staged.delete();
    }
  }

  Future<void> _replaceLiveDatabase(File staged, File live) async {
    var databaseClosed = false;
    var liveMoved = false;
    final directory = live.parent;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final rollback = File(
      '${directory.path}${Platform.pathSeparator}restore-$stamp.rollback',
    );

    try {
      await database.close();
      databaseClosed = true;
      await _removeSqliteSidecars(live.path);
      if (await live.exists()) {
        await live.rename(rollback.path);
        liveMoved = true;
      }
      await staged.rename(live.path);
      if (liveMoved) await rollback.delete();
    } catch (_) {
      if (databaseClosed && liveMoved && !await live.exists()) {
        await rollback.rename(live.path);
      }
      rethrow;
    } finally {
      if (await rollback.exists() && await live.exists()) {
        await rollback.delete();
      }
    }
  }

  Future<void> _writeBackup(File target) async {
    final directory = target.parent;
    await directory.create(recursive: true);
    final snapshot = File(
      '${target.path}.snapshot-${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    try {
      final path = snapshot.path.replaceAll("'", "''");
      await database.customStatement("VACUUM INTO '$path'");
      final digest = await sha256.bind(snapshot.openRead()).first;
      final header = utf8.encode('$_headerPrefix$digest\n');
      final output = target.openWrite();
      output.add(header);
      await output.flush();
      await snapshot.openRead().pipe(output);
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    } finally {
      if (await snapshot.exists()) await snapshot.delete();
    }
  }

  Future<void> _extractAndVerify(File backup, File staged) async {
    final headerLength = utf8
        .encode('$_headerPrefix${List.filled(64, '0').join()}\n')
        .length;
    final handle = await backup.open();
    late final String checksum;
    try {
      final header = utf8.decode(await handle.read(headerLength));
      final fields = header.split('\n');
      if (fields.length != 4 ||
          fields[0] != 'K360BACKUP' ||
          fields[1] != '1' ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(fields[2])) {
        throw const FormatException('The backup format is not supported.');
      }
      checksum = fields[2];
    } finally {
      await handle.close();
    }

    final actualChecksum = await sha256
        .bind(backup.openRead(headerLength))
        .first;
    if (actualChecksum.toString() != checksum) {
      throw const FormatException('The backup checksum does not match.');
    }
    try {
      await backup.openRead(headerLength).pipe(staged.openWrite());
    } catch (_) {
      if (await staged.exists()) await staged.delete();
      rethrow;
    }
  }

  Future<void> _validateDatabase(File staged) async {
    final validationDatabase = sqlite3.open(
      staged.path,
      mode: OpenMode.readOnly,
    );
    try {
      final integrity = validationDatabase.select('PRAGMA integrity_check');
      if (integrity.length != 1 || integrity.single.values.first != 'ok') {
        throw const FormatException(
          'The backup database failed integrity check.',
        );
      }
      final version =
          validationDatabase.select('PRAGMA user_version').single.values.first
              as int;
      if (version > database.schemaVersion) {
        throw const FormatException(
          'The backup was created by a newer app version.',
        );
      }
      final profileTable = validationDatabase.select(
        "SELECT name FROM sqlite_master "
        "WHERE type = 'table' AND name = 'local_business_profile'",
      );
      if (profileTable.isEmpty) {
        throw const FormatException('The backup is not a Karobar360 database.');
      }
    } finally {
      validationDatabase.dispose();
    }
  }

  Future<Directory> _backupDirectory() async {
    final databasePath = await _databasePath();
    return Directory(
      '${File(databasePath).parent.path}${Platform.pathSeparator}karobar360_backups',
    );
  }

  Future<String> _databasePath() async {
    final rows = await database.customSelect('PRAGMA database_list').get();
    final main = rows.firstWhere(
      (row) => row.data['name'] == 'main',
      orElse: () => throw UnsupportedError(
        'The active database file path is unavailable.',
      ),
    );
    final path = main.data['file'] as String?;
    if (path == null || path.isEmpty) {
      throw UnsupportedError(
        'Local file backups are not supported on this platform.',
      );
    }
    return path;
  }

  Future<void> _writeLastBackupTime(
    Directory directory,
    DateTime timestamp,
  ) async {
    await directory.create(recursive: true);
    await File(
      '${directory.path}${Platform.pathSeparator}last-backup',
    ).writeAsString(timestamp.toUtc().toIso8601String(), flush: true);
  }

  Future<void> _pruneDailyBackups(Directory directory) async {
    final files = await directory
        .list()
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    final pending = files.where(
      (file) =>
          file.uri.pathSegments.last.startsWith(_dailyPrefix) &&
          file.path.contains('$_backupExtension.pending-'),
    );
    for (final file in pending) {
      await file.delete();
    }
    final backups = files
        .where(
          (file) =>
              file.uri.pathSegments.last.startsWith(_dailyPrefix) &&
              file.path.endsWith(_backupExtension),
        )
        .toList();
    backups.sort((left, right) => right.path.compareTo(left.path));
    for (final backup in backups.skip(_retainedDailyBackups)) {
      await backup.delete();
    }
  }

  Future<void> _removeSqliteSidecars(String path) async {
    for (final suffix in const ['-wal', '-shm']) {
      final sidecar = File('$path$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
  }

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}';

  void _ensureNativePlatform() {
    if (kIsWeb) {
      throw UnsupportedError(
        'Local SQLite backup and restore are not available in the web app.',
      );
    }
  }
}
