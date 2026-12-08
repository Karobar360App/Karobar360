/// Boundary for future command synchronization with the authoritative server.
///
/// The implementation must preserve pending records and surface conflicts; it
/// must never resolve financial conflicts with silent last-write-wins.
abstract interface class SyncBoundary {
  Future<void> synchronizePendingOperations();
}
