import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../settings/business_profile_repository.dart';

/// Tamper-evident owner activity log.
///
/// Every discount, void (undo) and return made on the counter is written here
/// with a SHA-256 seal derived from the workspace device secret. Editing the
/// row through a raw SQLite editor breaks the seal.
final ownerAuditLogProvider = StreamProvider<List<AuditEvent>>((ref) {
  ref.keepAlive();
  final db = ref.watch(localDatabaseProvider);
  return (db.select(db.auditEvents)
        ..where((row) => row.entityType.equals('owner_audit'))
        ..orderBy([(row) => OrderingTerm.desc(row.occurredAt)])
        ..limit(200))
      .watch();
});

Future<void> logOwnerActivity(
  WidgetRef ref, {
  required String action,
  required String detail,
  String entityType = 'owner_audit',
  String entityId = '',
  int? amountPaisa,
}) async {
  final db = ref.read(localDatabaseProvider);
  String? secret;
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (profile != null) {
      secret = await ref
          .read(businessProfileRepositoryProvider)
          .ensureDeviceSigningSecret(profile.id);
    }
  } catch (_) {
    secret = null;
  }
  final payload = <String, dynamic>{
    'action': action,
    'detail': detail,
    'entity': entityType,
    'entity_id': entityId,
    'amount_paisa': amountPaisa,
    'at': DateTime.now().toUtc().toIso8601String(),
  };
  final seal = secret == null
      ? null
      : computeTamperSeal(deviceSigningSecret: secret, fields: payload);
  await db
      .into(db.auditEvents)
      .insert(
        AuditEventsCompanion.insert(
          id: 'owner-audit-${DateTime.now().microsecondsSinceEpoch}',
          entityType: 'owner_audit',
          entityId: entityId,
          action: action,
          reason: Value(detail),
          snapshotJson: Value(jsonEncode({'data': payload, 'seal': seal})),
          occurredAt: DateTime.now().toUtc(),
        ),
      );
}

/// True when the stored seal still matches the logged payload.
bool ownerAuditSealValid(
  AuditEvent event, {
  required String deviceSigningSecret,
}) {
  final raw = event.snapshotJson;
  if (raw == null) return false;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return false;
    final data = decoded['data'];
    final seal = decoded['seal'];
    if (data is! Map<String, dynamic> || seal is! String) return false;
    final expected = computeTamperSeal(
      deviceSigningSecret: deviceSigningSecret,
      fields: data,
    );
    return expected == seal;
  } on FormatException {
    return false;
  }
}
