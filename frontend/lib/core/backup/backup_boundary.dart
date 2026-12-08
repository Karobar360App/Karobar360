/// Boundary for future encrypted backup and restore implementations.
///
/// No backup operation is available in Phase 01.
abstract interface class BackupBoundary {
  Future<void> createEncryptedBackup();

  Future<void> restoreVerifiedBackup();
}
