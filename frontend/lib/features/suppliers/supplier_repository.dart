import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final supplierRepositoryProvider = Provider<SupplierRepository>(
  (ref) => SupplierRepository(ref.watch(localDatabaseProvider)),
);

final suppliersProvider = StreamProvider<List<Supplier>>((ref) {
  ref.keepAlive();
  return ref.watch(supplierRepositoryProvider).watchSuppliers();
});

class SupplierDraft {
  const SupplierDraft({
    required this.name,
    required this.contactName,
    required this.phone,
    required this.address,
    required this.market,
    required this.notes,
    required this.isActive,
  });

  final String name;
  final String? contactName;
  final String? phone;
  final String? address;
  final String? market;
  final String? notes;
  final bool isActive;
}

class SupplierRepository {
  SupplierRepository(this._database);

  final LocalDatabase _database;

  Stream<List<Supplier>> watchSuppliers() => (_database.select(
    _database.suppliers,
  )..orderBy([(supplier) => OrderingTerm.asc(supplier.name)])).watch();

  Future<Supplier?> getById(String id) => (_database.select(
    _database.suppliers,
  )..where((supplier) => supplier.id.equals(id))).getSingleOrNull();

  Future<void> save(SupplierDraft draft, {String? id}) async {
    _validate(draft);
    await _database.transaction(() async {
      final existing = id == null ? null : await getById(id);
      if (id != null && existing == null) {
        throw const SupplierValidationException('Supplier no longer exists.');
      }
      final now = DateTime.now().toUtc();
      await _database
          .into(_database.suppliers)
          .insertOnConflictUpdate(
            SuppliersCompanion.insert(
              id: id ?? _newId(),
              name: draft.name.trim(),
              contactName: Value(_optional(draft.contactName)),
              phone: Value(_optional(draft.phone)),
              address: Value(_optional(draft.address)),
              market: Value(_optional(draft.market)),
              notes: Value(_optional(draft.notes)),
              isActive: Value(draft.isActive),
              createdAt: existing?.createdAt ?? now,
              updatedAt: now,
            ),
          );
    });
  }

  void _validate(SupplierDraft draft) {
    final name = draft.name.trim();
    if (name.isEmpty || name.length > 160) {
      throw const SupplierValidationException(
        'Supplier name is required (max 160 characters).',
      );
    }
    if ((draft.contactName?.trim().length ?? 0) > 160 ||
        (draft.phone?.trim().length ?? 0) > 40 ||
        (draft.market?.trim().length ?? 0) > 120) {
      throw const SupplierValidationException('A contact field is too long.');
    }
  }

  String? _optional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String _newId() =>
      'supplier-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
  static int _counter = 0;
}

class SupplierValidationException implements Exception {
  const SupplierValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}
