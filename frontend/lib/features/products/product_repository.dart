import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';

import '../../core/business/business_type.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final productRepositoryProvider = Provider<ProductRepository>(
  (ref) => ProductRepository(ref.watch(localDatabaseProvider)),
);

final productsProvider = StreamProvider<List<ProductRecord>>((ref) {
  ref.keepAlive();
  return ref.watch(productRepositoryProvider).watchProducts();
});

class ProductUnitValue {
  const ProductUnitValue({required this.name, required this.baseUnitsMicros});

  final String name;
  final int baseUnitsMicros;
}

class ProductRecord {
  const ProductRecord({required this.product, required this.units});

  final Product product;
  final List<ProductUnitValue> units;
}

class ProductDraft {
  const ProductDraft({
    required this.name,
    required this.sku,
    required this.barcode,
    required this.category,
    required this.brand,
    required this.description,
    this.iconName,
    required this.purchasePricePaisa,
    required this.sellingPricePaisa,
    required this.minimumSellingPricePaisa,
    this.wholesalePricePaisa,
    this.packSizeMicros = 0,
    required this.baseUnit,
    required this.openingStockMicros,
    required this.minimumStockMicros,
    required this.isActive,
    required this.units,
    this.isService = false,
    this.customTag,
    this.customFields = const {},
    this.expiryDate,
    this.serialOrImei,
  });

  final String name;
  final String sku;
  final String? barcode;
  final String? category;
  final String? brand;
  final String? description;
  final String? iconName;
  final int purchasePricePaisa;
  final int sellingPricePaisa;
  final int? minimumSellingPricePaisa;
  /// Wholesale (Holsale) rate per base unit, or null when not offered.
  final int? wholesalePricePaisa;
  /// Base units in one full pack / carton. 0 means no pack selling.
  final int packSizeMicros;
  final String baseUnit;
  final int openingStockMicros;
  final int minimumStockMicros;
  final bool isActive;
  final List<ProductUnitValue> units;
  final bool isService;
  final String? customTag;
  final Map<String, String> customFields;

  /// Optional batch expiry date (Kiryana, pharmacy, electronics).
  final DateTime? expiryDate;

  /// Optional serial number / IMEI for serial-tracked products.
  final String? serialOrImei;
}

class ProductRepository {
  ProductRepository(this._database);

  final LocalDatabase _database;

  Stream<List<ProductRecord>> watchProducts() {
    // One query for products plus one for all units (grouped in memory):
    // keeps a 5,000+ SKU catalog loading fast instead of one query per item.
    return (_database.select(_database.products)
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .watch()
        .asyncMap((rows) async {
          final allUnits = await (_database.select(
            _database.productUnits,
          )..orderBy([(unit) => OrderingTerm.asc(unit.name)])).get();
          final unitsByProduct = <String, List<ProductUnitValue>>{};
          for (final unit in allUnits) {
            unitsByProduct
                .putIfAbsent(unit.productId, () => [])
                .add(
                  ProductUnitValue(
                    name: unit.name,
                    baseUnitsMicros: unit.baseUnitsMicros,
                  ),
                );
          }
          return [
            for (final product in rows)
              ProductRecord(
                product: product,
                units: unitsByProduct[product.id] ?? const [],
              ),
          ];
        });
  }

  /// Seeds the starter sample items for a business type. Existing names are
  /// skipped, so running this twice never creates duplicates.
  Future<int> seedStarterProducts(List<StarterProduct> starters) async {
    final existing = await (_database.select(_database.products)).get();
    final names = existing
        .map((product) => product.name.trim().toLowerCase())
        .toSet();
    final skus = existing.map((product) => product.sku.toLowerCase()).toSet();
    var inserted = 0;
    for (final item in starters) {
      if (names.contains(item.name.trim().toLowerCase())) continue;
      var sku = item.name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
      if (sku.length > 12) sku = sku.substring(0, 12);
      if (sku.length < 3) sku = 'ITEM'.substring(0, 3);
      var suffix = 1;
      var candidate = sku;
      while (skus.contains(candidate.toLowerCase())) {
        candidate = '$sku-$suffix';
        suffix++;
      }
      skus.add(candidate.toLowerCase());
      await save(
        ProductDraft(
          name: item.name,
          sku: candidate,
          barcode: null,
          category: item.category,
          brand: null,
          description: null,
          purchasePricePaisa: item.costPaisa,
          sellingPricePaisa: item.pricePaisa,
          minimumSellingPricePaisa: null,
          baseUnit: item.unit,
          openingStockMicros: item.stock * quantityScale,
          minimumStockMicros: 3 * quantityScale,
          isActive: true,
          units: const [],
          isService: item.stock == 0,
        ),
      );
      inserted++;
    }
    return inserted;
  }

  Future<void> save(ProductDraft draft, {String? id}) async {
    _validateDraft(draft);
    final now = DateTime.now().toUtc();
    final productId = id ?? _newId();

    await _database.transaction(() async {
      final existing = id == null
          ? null
          : await (_database.select(
              _database.products,
            )..where((product) => product.id.equals(id))).getSingleOrNull();
      if (id != null && existing == null) {
        throw const ProductValidationException('Product no longer exists.');
      }
      if (existing != null &&
          existing.openingStockMicros != draft.openingStockMicros) {
        throw const ProductValidationException(
          'Opening stock cannot be changed after creation. Record a stock adjustment instead.',
        );
      }
      if (draft.isService) {
        if (existing == null && draft.openingStockMicros != 0) {
          throw const ProductValidationException(
            'Service items cannot have opening stock.',
          );
        }
        final movements = await (_database.select(
          _database.stockMovements,
        )..where((movement) => movement.productId.equals(productId))).get();
        final currentStock = movements.fold<int>(
          0,
          (quantity, movement) => quantity + movement.quantityDeltaMicros,
        );
        if (currentStock != 0) {
          throw const ProductValidationException(
            'A product with on-hand stock cannot be changed to a service item.',
          );
        }
      }
      final productsWithSku =
          await (_database.select(_database.products)..where(
                (product) =>
                    product.sku.lower().equals(draft.sku.trim().toLowerCase()),
              ))
              .get();
      if (productsWithSku.any((product) => product.id != productId)) {
        throw const ProductValidationException('Product code already exists.');
      }
      final barcode = _optional(draft.barcode);
      if (barcode != null) {
        final productsWithBarcode =
            await (_database.select(_database.products)..where(
                  (product) =>
                      product.barcode.lower().equals(barcode.toLowerCase()),
                ))
                .get();
        if (productsWithBarcode.any((product) => product.id != productId)) {
          throw const ProductValidationException('Barcode already exists.');
        }
      }
      await _database
          .into(_database.products)
          .insertOnConflictUpdate(
            ProductsCompanion.insert(
              id: productId,
              name: draft.name.trim(),
              sku: draft.sku.trim(),
              barcode: Value(barcode),
              category: Value(_optional(draft.category)),
              brand: Value(_optional(draft.brand)),
              description: Value(_optional(draft.description)),
              iconName: Value(_optional(draft.iconName)),
              isService: Value(draft.isService),
              customTag: Value(_optional(draft.customTag)),
              customFieldsJson: Value(jsonEncode(draft.customFields)),
              expiryDate: Value(draft.expiryDate),
              serialOrImei: Value(_optional(draft.serialOrImei)),
              purchasePricePaisa: draft.purchasePricePaisa,
              sellingPricePaisa: draft.sellingPricePaisa,
              wholesalePricePaisa: Value(draft.wholesalePricePaisa),
              packSizeMicros: Value(draft.packSizeMicros),
              minimumSellingPricePaisa: Value(draft.minimumSellingPricePaisa),
              baseUnit: draft.baseUnit.trim(),
              openingStockMicros: Value(draft.openingStockMicros),
              minimumStockMicros: Value(draft.minimumStockMicros),
              isActive: Value(draft.isActive),
              createdAt: existing?.createdAt ?? now,
              updatedAt: now,
            ),
          );
      await (_database.delete(
        _database.productUnits,
      )..where((unit) => unit.productId.equals(productId))).go();
      for (final unit in draft.units) {
        await _database
            .into(_database.productUnits)
            .insert(
              ProductUnitsCompanion.insert(
                id: _newId(),
                productId: productId,
                name: unit.name.trim(),
                baseUnitsMicros: unit.baseUnitsMicros,
              ),
            );
      }
      // Opening stock is a once-only, auditable opening event.
      if (existing == null && draft.openingStockMicros > 0) {
        final openingJournalId = 'opening-$productId';
        final openingValue =
            ((BigInt.from(draft.openingStockMicros) *
                            BigInt.from(draft.purchasePricePaisa) +
                        BigInt.from(quantityScale ~/ 2)) ~/
                    BigInt.from(quantityScale))
                .toInt();
        await _database
            .into(_database.stockMovements)
            .insert(
              StockMovementsCompanion.insert(
                id: 'opening-movement-$productId',
                productId: productId,
                sourceType: 'opening_stock',
                sourceId: productId,
                sourceLineId: Value(productId),
                quantityDeltaMicros: draft.openingStockMicros,
                valueDeltaPaisa: openingValue,
                averageCostPaisaPerUnitMicros:
                    draft.purchasePricePaisa * quantityScale,
                reason: const Value(
                  'Opening stock entered with product creation',
                ),
                occurredAt: now,
              ),
            );
        await _database
            .into(_database.journalEntries)
            .insert(
              JournalEntriesCompanion.insert(
                id: openingJournalId,
                sourceType: 'opening_stock',
                sourceId: productId,
                occurredAt: now,
              ),
            );
        await _database
            .into(_database.journalLines)
            .insert(
              JournalLinesCompanion.insert(
                id: '$openingJournalId-inventory',
                journalId: openingJournalId,
                accountCode: 'inventory',
                debitPaisa: Value(openingValue),
              ),
            );
        await _database
            .into(_database.auditEvents)
            .insert(
              AuditEventsCompanion.insert(
                id: 'opening-audit-$productId',
                entityType: 'stock',
                entityId: productId,
                action: 'opening_stock_created',
                reason: const Value(
                  'Opening stock entered with product creation',
                ),
                occurredAt: now,
              ),
            );
        await _database
            .into(_database.journalLines)
            .insert(
              JournalLinesCompanion.insert(
                id: '$openingJournalId-equity',
                journalId: openingJournalId,
                accountCode: 'opening_equity',
                creditPaisa: Value(openingValue),
              ),
            );
      }
    });
  }

  void _validateDraft(ProductDraft draft) {
    if (draft.name.trim().isEmpty || draft.name.trim().length > 160) {
      throw const ProductValidationException(
        'Product name is required (max 160 characters).',
      );
    }
    if (draft.sku.trim().isEmpty || draft.sku.trim().length > 64) {
      throw const ProductValidationException(
        'Product code is required (max 64 characters).',
      );
    }
    if (_optional(draft.category) == null) {
      throw const ProductValidationException('Category is required.');
    }
    if (draft.baseUnit.trim().isEmpty || draft.baseUnit.trim().length > 40) {
      throw const ProductValidationException(
        'Base unit is required (max 40 characters).',
      );
    }
    if (draft.purchasePricePaisa < 0 ||
        draft.sellingPricePaisa < 0 ||
        (draft.wholesalePricePaisa != null && draft.wholesalePricePaisa! < 0) ||
        draft.packSizeMicros < 0 ||
        (draft.minimumSellingPricePaisa != null &&
            draft.minimumSellingPricePaisa! < 0) ||
        draft.openingStockMicros < 0 ||
        draft.minimumStockMicros < 0) {
      throw const ProductValidationException(
        'Prices and stock quantities cannot be negative.',
      );
    }
    if ((draft.customTag?.trim().length ?? 0) > 100 ||
        draft.customFields.length > 2 ||
        draft.customFields.entries.any(
          (entry) =>
              entry.key.trim().isEmpty ||
              entry.key.trim().length > 80 ||
              entry.value.length > 500,
        )) {
      throw const ProductValidationException(
        'Use at most two custom fields with labels up to 80 and values up to 500 characters.',
      );
    }
    final names = <String>{draft.baseUnit.trim().toLowerCase()};
    for (final unit in draft.units) {
      final name = unit.name.trim();
      if (name.isEmpty || name.length > 40 || !names.add(name.toLowerCase())) {
        throw const ProductValidationException(
          'Selling unit names must be present and unique for this product.',
        );
      }
      if (unit.baseUnitsMicros <= 0) {
        throw const ProductValidationException(
          'Unit conversion must be greater than zero.',
        );
      }
    }
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';

  static int _idCounter = 0;

  String? _optional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

class ProductValidationException implements Exception {
  const ProductValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Parses a decimal string into a scaled integer without binary floating point.
int? parseScaled(String input, {required int scaleDigits}) {
  if (scaleDigits < 0 || scaleDigits > 9) return null;
  final value = input.trim();
  final match = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(value);
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  final fraction = match.group(2) ?? '';
  if (whole == null || fraction.length > scaleDigits) return null;
  final scale = _powerOfTen(scaleDigits);
  final paddedFraction = int.parse(
    fraction.padRight(scaleDigits, '0').isEmpty
        ? '0'
        : fraction.padRight(scaleDigits, '0'),
  );
  const maxSafeInteger = 9007199254740991;
  if (whole > (maxSafeInteger - paddedFraction) ~/ scale) return null;
  return whole * scale + paddedFraction;
}

String formatScaled(int value, {required int scaleDigits}) {
  final scale = _powerOfTen(scaleDigits);
  final whole = value ~/ scale;
  final fraction = (value % scale).toString().padLeft(scaleDigits, '0');
  final trimmed = fraction.replaceFirst(RegExp(r'0+$'), '');
  return trimmed.isEmpty ? '$whole' : '$whole.$trimmed';
}

int _powerOfTen(int power) {
  var result = 1;
  for (var i = 0; i < power; i++) {
    result *= 10;
  }
  return result;
}
