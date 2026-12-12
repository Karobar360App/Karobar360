import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => CustomerRepository(ref.watch(localDatabaseProvider)),
);

final customersProvider = StreamProvider<List<Customer>>((ref) {
  ref.keepAlive();
  return ref.watch(customerRepositoryProvider).watchCustomers();
});

/// Paged customer list for list screens. `limit` grows in steps of 50 while
/// the user scrolls, so a 10M+ row workspace never loads every shop at once.
final customersPageProvider = StreamProvider.family<List<Customer>, int>(
  (ref, limit) =>
      ref.watch(customerRepositoryProvider).watchCustomers(limit: limit),
);

/// Open udhaar per customer, computed in SQLite with GROUP BY so the list
/// screen reads a small summary map instead of every ledger row.
final customerBalancesProvider = StreamProvider<Map<String, int>>((ref) {
  ref.keepAlive();
  final database = ref.watch(localDatabaseProvider);
  return database
      .customSelect(
        '''
        SELECT customer_id, SUM(receivable_delta_paisa) AS balance
        FROM customer_ledger_entries
        GROUP BY customer_id
        ''',
        readsFrom: {database.customerLedgerEntries},
      )
      .watch()
      .map(
        (rows) => {
          for (final row in rows)
            row.read<String>('customer_id'): row.read<int>('balance'),
        },
      );
});

final customerProductPriceVersionsProvider =
    StreamProvider.family<List<CustomerProductPrice>, String>(
      (ref, customerId) => ref
          .watch(customerRepositoryProvider)
          .watchProductPriceVersions(customerId),
    );

final customerCategoryPriceVersionsProvider =
    StreamProvider.family<List<CustomerCategoryPrice>, String>(
      (ref, customerId) => ref
          .watch(customerRepositoryProvider)
          .watchCategoryPriceVersions(customerId),
    );

class CustomerDraft {
  const CustomerDraft({
    required this.shopName,
    required this.contactName,
    required this.phone,
    required this.address,
    required this.market,
    required this.creditLimitPaisa,
    required this.notes,
    required this.isActive,
  });

  final String shopName;
  final String? contactName;
  final String? phone;
  final String? address;
  final String? market;
  final int? creditLimitPaisa;
  final String? notes;
  final bool isActive;
}

enum PriceSource {
  customerUnit,
  customerProduct,
  customerCategory,
  productDefault,
}

class PriceQuote {
  const PriceQuote({
    required this.customerId,
    required this.productId,
    required this.unitName,
    required this.pricePaisa,
    required this.minimumPricePaisa,
    required this.source,
    required this.capturedAt,
  });

  final String customerId;
  final String productId;
  final String unitName;
  final int pricePaisa;
  final int? minimumPricePaisa;
  final PriceSource source;
  final DateTime capturedAt;

  bool get isBelowMinimum =>
      minimumPricePaisa != null && pricePaisa < minimumPricePaisa!;
}

class CustomerRepository {
  CustomerRepository(this._database);

  final LocalDatabase _database;

  Stream<List<Customer>> watchCustomers({int? limit}) {
    final query = _database.select(_database.customers)
      ..orderBy([(customer) => OrderingTerm.asc(customer.shopName)]);
    if (limit != null) query.limit(limit);
    return query.watch();
  }

  Future<Customer?> getById(String id) => (_database.select(
    _database.customers,
  )..where((customer) => customer.id.equals(id))).getSingleOrNull();

  Future<void> save(CustomerDraft draft, {String? id}) async {
    _validate(draft);
    await _database.transaction(() async {
      final existing = id == null ? null : await getById(id);
      if (id != null && existing == null) {
        throw const CustomerValidationException('Customer no longer exists.');
      }
      final now = DateTime.now().toUtc();
      await _database
          .into(_database.customers)
          .insertOnConflictUpdate(
            CustomersCompanion.insert(
              id: id ?? _newId(),
              shopName: draft.shopName.trim(),
              contactName: Value(_optional(draft.contactName)),
              phone: Value(_optional(draft.phone)),
              address: Value(_optional(draft.address)),
              market: Value(_optional(draft.market)),
              notes: Value(_optional(draft.notes)),
              creditLimitPaisa: Value(draft.creditLimitPaisa),
              isActive: Value(draft.isActive),
              createdAt: existing?.createdAt ?? now,
              updatedAt: now,
            ),
          );
    });
  }

  Stream<List<CustomerProductPrice>> watchProductPriceVersions(
    String customerId,
  ) =>
      (_database.select(_database.customerProductPrices)
            ..where((row) => row.customerId.equals(customerId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.recordedAt),
              (row) => OrderingTerm.desc(row.id),
            ]))
          .watch();

  Stream<List<CustomerCategoryPrice>> watchCategoryPriceVersions(
    String customerId,
  ) =>
      (_database.select(_database.customerCategoryPrices)
            ..where((row) => row.customerId.equals(customerId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.recordedAt),
              (row) => OrderingTerm.desc(row.id),
            ]))
          .watch();

  Future<void> setProductRate({
    required String customerId,
    required String productId,
    required String unitName,
    required int? pricePaisa,
  }) async {
    final customer = await getById(customerId);
    final product = await (_database.select(
      _database.products,
    )..where((row) => row.id.equals(productId))).getSingleOrNull();
    if (customer == null || product == null) {
      throw const CustomerValidationException(
        'Customer or product was not found.',
      );
    }
    if (pricePaisa != null && pricePaisa < 0) {
      throw const CustomerValidationException('Price cannot be negative.');
    }
    final key = unitName.trim().toLowerCase();
    if (key != product.baseUnit.toLowerCase()) {
      final unit =
          await (_database.select(_database.productUnits)
                ..where((row) => row.productId.equals(productId))
                ..where((row) => row.name.lower().equals(key)))
              .getSingleOrNull();
      if (unit == null) {
        throw const CustomerValidationException(
          'Choose a unit configured for this product.',
        );
      }
    }
    await _database
        .into(_database.customerProductPrices)
        .insert(
          CustomerProductPricesCompanion.insert(
            id: _newId(),
            customerId: customerId,
            productId: productId,
            unitKey: key,
            pricePaisa: Value(pricePaisa),
            recordedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> setCategoryRate({
    required String customerId,
    required String category,
    required int? pricePaisa,
  }) async {
    if (await getById(customerId) == null) {
      throw const CustomerValidationException('Customer was not found.');
    }
    final key = category.trim().toLowerCase();
    if (key.isEmpty || key.length > 120) {
      throw const CustomerValidationException('Enter a valid category.');
    }
    if (pricePaisa != null && pricePaisa < 0) {
      throw const CustomerValidationException('Price cannot be negative.');
    }
    await _database
        .into(_database.customerCategoryPrices)
        .insert(
          CustomerCategoryPricesCompanion.insert(
            id: _newId(),
            customerId: customerId,
            categoryKey: key,
            pricePaisa: Value(pricePaisa),
            recordedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<PriceQuote> resolvePrice({
    required String customerId,
    required String productId,
    required String unitName,
  }) async {
    final customer = await getById(customerId);
    final product = await (_database.select(
      _database.products,
    )..where((row) => row.id.equals(productId))).getSingleOrNull();
    if (customer == null || product == null) {
      throw const CustomerValidationException(
        'Customer or product was not found.',
      );
    }
    final unitKey = unitName.trim().toLowerCase();
    final baseUnitKey = product.baseUnit.toLowerCase();
    var factorMicros = quantityScale;
    if (unitKey != baseUnitKey) {
      final unit =
          await (_database.select(_database.productUnits)
                ..where((row) => row.productId.equals(productId))
                ..where((row) => row.name.lower().equals(unitKey)))
              .getSingleOrNull();
      if (unit == null) {
        throw const CustomerValidationException(
          'Choose a unit configured for this product.',
        );
      }
      factorMicros = unit.baseUnitsMicros;
    }

    final exact = await _latestProductRate(customerId, productId, unitKey);
    if (exact?.pricePaisa != null) {
      return _quote(
        customerId,
        productId,
        unitName,
        exact!.pricePaisa!,
        product.minimumSellingPricePaisa,
        quantityScale,
        factorMicros,
        PriceSource.customerUnit,
      );
    }
    if (unitKey != baseUnitKey) {
      final base = await _latestProductRate(customerId, productId, baseUnitKey);
      if (base?.pricePaisa != null) {
        return _quote(
          customerId,
          productId,
          unitName,
          base!.pricePaisa!,
          product.minimumSellingPricePaisa,
          factorMicros,
          factorMicros,
          PriceSource.customerProduct,
        );
      }
    }
    if (product.category != null) {
      final category = product.category!.trim().toLowerCase();
      final categoryRate =
          await (_database.select(_database.customerCategoryPrices)
                ..where((row) => row.customerId.equals(customerId))
                ..where((row) => row.categoryKey.equals(category))
                ..orderBy([
                  (row) => OrderingTerm.desc(row.recordedAt),
                  (row) => OrderingTerm.desc(row.id),
                ])
                ..limit(1))
              .getSingleOrNull();
      if (categoryRate?.pricePaisa != null) {
        return _quote(
          customerId,
          productId,
          unitName,
          categoryRate!.pricePaisa!,
          product.minimumSellingPricePaisa,
          factorMicros,
          factorMicros,
          PriceSource.customerCategory,
        );
      }
    }
    return _quote(
      customerId,
      productId,
      unitName,
      product.sellingPricePaisa,
      product.minimumSellingPricePaisa,
      factorMicros,
      factorMicros,
      PriceSource.productDefault,
    );
  }

  Future<CustomerProductPrice?> _latestProductRate(
    String customerId,
    String productId,
    String unitKey,
  ) =>
      (_database.select(_database.customerProductPrices)
            ..where((row) => row.customerId.equals(customerId))
            ..where((row) => row.productId.equals(productId))
            ..where((row) => row.unitKey.equals(unitKey))
            ..orderBy([
              (row) => OrderingTerm.desc(row.recordedAt),
              (row) => OrderingTerm.desc(row.id),
            ])
            ..limit(1))
          .getSingleOrNull();

  PriceQuote _quote(
    String customerId,
    String productId,
    String unitName,
    int baseRatePaisa,
    int? minimumBaseRatePaisa,
    int rateFactorMicros,
    int minimumFactorMicros,
    PriceSource source,
  ) {
    final price = _scalePaisa(baseRatePaisa, rateFactorMicros);
    return PriceQuote(
      customerId: customerId,
      productId: productId,
      unitName: unitName,
      pricePaisa: price,
      minimumPricePaisa: minimumBaseRatePaisa == null
          ? null
          : _scalePaisa(minimumBaseRatePaisa, minimumFactorMicros),
      source: source,
      capturedAt: DateTime.now().toUtc(),
    );
  }

  int _scalePaisa(int paisa, int factorMicros) {
    final numerator = BigInt.from(paisa) * BigInt.from(factorMicros);
    final scale = BigInt.from(quantityScale);
    final rounded = (numerator + (scale ~/ BigInt.from(2))) ~/ scale;
    if (rounded > BigInt.from(9007199254740991)) {
      throw const CustomerValidationException('Resolved price is too large.');
    }
    return rounded.toInt();
  }

  void _validate(CustomerDraft draft) {
    final name = draft.shopName.trim();
    if (name.isEmpty || name.length > 160) {
      throw const CustomerValidationException(
        'Shop name is required (max 160 characters).',
      );
    }
    if (draft.creditLimitPaisa != null && draft.creditLimitPaisa! < 0) {
      throw const CustomerValidationException(
        'Credit limit cannot be negative.',
      );
    }
    if ((draft.contactName?.trim().length ?? 0) > 160 ||
        (draft.phone?.trim().length ?? 0) > 40 ||
        (draft.market?.trim().length ?? 0) > 120) {
      throw const CustomerValidationException('A contact field is too long.');
    }
  }

  String? _optional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String _newId() =>
      'customer-rate-${DateTime.now().microsecondsSinceEpoch}-${(_counter++).toString().padLeft(8, '0')}';
  static int _counter = 0;
}

class CustomerValidationException implements Exception {
  const CustomerValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}
