/// Boundary for a future platform-backed credential store.
///
/// Implementations must use the platform's secure storage facilities. This
/// interface deliberately provides no insecure in-memory or file fallback.
abstract interface class CredentialStore {
  Future<void> write(String key, String value);

  Future<String?> read(String key);

  Future<void> delete(String key);
}
