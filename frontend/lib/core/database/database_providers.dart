import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backup/local_backup_service.dart';
import 'local_database.dart';

final profileRegistryDatabaseProvider = Provider<LocalDatabase>((ref) {
  final database = LocalDatabase();
  ref.onDispose(database.close);
  return database;
});

final activeBusinessIdProvider = NotifierProvider<ActiveBusinessSelection, String?>(
  ActiveBusinessSelection.new,
);

class ActiveBusinessSelection extends Notifier<String?> {
  @override
  String? build() => 'current';

  void select(String businessId) => state = businessId;
}

final localDatabaseProvider = Provider<LocalDatabase>((ref) {
  final businessId = ref.watch(activeBusinessIdProvider);
  final registry = ref.watch(profileRegistryDatabaseProvider);
  if (businessId == null || businessId == 'current') return registry;

  final database = LocalDatabase.named('karobar360-$businessId');
  ref.onDispose(database.close);
  return database;
});

final dailySafetyBackupProvider = FutureProvider<void>((ref) async {
  if (kIsWeb) return;
  final database = ref.watch(localDatabaseProvider);
  await LocalBackupService(database).createDailySafetyBackup();
});
