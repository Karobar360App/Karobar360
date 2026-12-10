/// Legacy boundary retained for callers that may add encrypted backups later.
///
/// The current local checksum-verified workflow lives in LocalBackupService.
abstract interface class BackupBoundary {
  Future<void> createEncryptedBackup();

  Future<void> restoreVerifiedBackup();
}
