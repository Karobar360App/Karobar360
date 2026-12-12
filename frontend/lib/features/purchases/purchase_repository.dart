import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final _scale = BigInt.from(quantityScale);
// WAC is stored as millionths of a paisa per base unit. Quantity is also
// millionths of a base unit, so their product is divided by 1e12 to get paisa.
final _moneyScale = BigInt.from(quantityScale) * BigInt.from(quantityScale);

final purchaseRepositoryProvider = Provider<PurchaseRepository>(
  (ref) => PurchaseRepository(ref.watch(localDatabaseProvider)),
);

final inventorySummaryProvider = StreamProvider<List<InventoryBalance>>((ref) {
  ref.keepAlive();
  return ref.watch(purchaseRepositoryProvider).watchInventory();
});

class PurchaseLineDraft {
  const PurchaseLineDraft({
    required this.productId,
    required this.unitName,
    required this.unitFactorMicros,
    required this.quantityMicros,
    required this.ratePaisa,
    this.discountPaisa = 0,
  });
  final String productId;
  final String unitName;
  final int unitFactorMicros;
  final int quantityMicros;
  final int ratePaisa;
  final int discountPaisa;
}

class PurchaseOrderDraft {
  const PurchaseOrderDraft({
    required this.supplierId,
    required this.lines,
    this.notes,
  });
  final String supplierId;
  final List<PurchaseLineDraft> lines;
  final String? notes;
}

class PurchaseReceiptDraft {
  const PurchaseReceiptDraft({
    required this.supplierId,
    required this.invoiceNumber,
    required this.lines,
    required this.freightPaisa,
    required this.cashPaidPaisa,
    this.discountPaisa = 0,
    this.advancesAppliedPaisa = 0,
    this.orderId,
    this.dueDate,
  });
  final String supplierId;
  final String invoiceNumber;
  final List<PurchaseLineDraft> lines;
  final int freightPaisa;
  final int discountPaisa;
  final int cashPaidPaisa;
  final int advancesAppliedPaisa;
  final String? orderId;
  final DateTime? dueDate;
}

class InventoryBalance {
  const InventoryBalance({
    required this.product,
    required this.quantityMicros,
    required this.valuePaisa,
    required this.averageCostPaisaPerUnitMicros,
    this.soldTodayMicros = 0,
    this.inflowMicros = 0,
  });
  final Product product;
  final int quantityMicros;
  final int valuePaisa;
  final int averageCostPaisaPerUnitMicros;

  /// Quantity sold today (sales_delivery movements, local day).
  final int soldTodayMicros;

  /// Total positive inflow (opening stock, purchases, restocks).
  final int inflowMicros;
}

class PurchaseRepository {
  PurchaseRepository(this.db);
  final LocalDatabase db;

  Stream<List<InventoryBalance>> watchInventory() {
    late final StreamController<List<InventoryBalance>> controller;
    late final StreamSubscription<List<Product>> productsSubscription;
    late final StreamSubscription<List<StockMovement>> movementsSubscription;
    List<Product>? products;
    List<StockMovement>? movements;

    void emitIfReady() {
      final currentProducts = products;
      final currentMovements = movements;
      if (currentProducts == null || currentMovements == null) return;

      final quantities = <String, int>{};
      final values = <String, int>{};
      final soldToday = <String, int>{};
      final inflow = <String, int>{};
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final tomorrowStart = todayStart.add(const Duration(days: 1));
      for (final movement in currentMovements) {
        quantities.update(
          movement.productId,
          (quantity) => quantity + movement.quantityDeltaMicros,
          ifAbsent: () => movement.quantityDeltaMicros,
        );
        values.update(
          movement.productId,
          (value) => value + movement.valueDeltaPaisa,
          ifAbsent: () => movement.valueDeltaPaisa,
        );
        if (movement.quantityDeltaMicros > 0) {
          inflow.update(
            movement.productId,
            (total) => total + movement.quantityDeltaMicros,
            ifAbsent: () => movement.quantityDeltaMicros,
          );
        }
        if (movement.sourceType == 'sales_delivery' &&
            movement.quantityDeltaMicros < 0) {
          final occurred = movement.occurredAt.toLocal();
          if (!occurred.isBefore(todayStart) &&
              occurred.isBefore(tomorrowStart)) {
            soldToday.update(
              movement.productId,
              (total) => total - movement.quantityDeltaMicros,
              ifAbsent: () => -movement.quantityDeltaMicros,
            );
          }
        }
      }
      controller.add([
        for (final product in currentProducts)
          _inventoryBalance(
            product,
            quantities[product.id] ?? 0,
            values[product.id] ?? 0,
            soldTodayMicros: soldToday[product.id] ?? 0,
            inflowMicros: inflow[product.id] ?? 0,
          ),
      ]);
    }

    controller = StreamController<List<InventoryBalance>>(
      onListen: () {
        productsSubscription = db.select(db.products).watch().listen((rows) {
          products = rows;
          emitIfReady();
        }, onError: controller.addError);
        movementsSubscription = db.select(db.stockMovements).watch().listen((
          rows,
        ) {
          movements = rows;
          emitIfReady();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await productsSubscription.cancel();
        await movementsSubscription.cancel();
      },
    );
    return controller.stream;
  }

  InventoryBalance _inventoryBalance(
    Product product,
    int quantity,
    int value, {
    int soldTodayMicros = 0,
    int inflowMicros = 0,
  }) => InventoryBalance(
    product: product,
    quantityMicros: quantity,
    valuePaisa: value,
    soldTodayMicros: soldTodayMicros,
    inflowMicros: inflowMicros,
    averageCostPaisaPerUnitMicros: quantity == 0
        ? 0
        : _round(BigInt.from(value) * _moneyScale, BigInt.from(quantity)),
  );

  Future<String> createOrder(PurchaseOrderDraft draft) async {
    _validateLines(draft.lines);
    final id = _id('po');
    await db.transaction(() async {
      await _requireSupplier(draft.supplierId);
      await db
          .into(db.purchaseOrders)
          .insert(
            PurchaseOrdersCompanion.insert(
              id: id,
              number: 'PO-${DateTime.now().microsecondsSinceEpoch}',
              supplierId: draft.supplierId,
              notes: Value(_clean(draft.notes)),
              orderedAt: DateTime.now().toUtc(),
              createdAt: DateTime.now().toUtc(),
            ),
          );
      for (final line in draft.lines) {
        await _requireProduct(line.productId);
        await db
            .into(db.purchaseOrderItems)
            .insert(
              PurchaseOrderItemsCompanion.insert(
                id: _id('poi'),
                orderId: id,
                productId: line.productId,
                unitName: line.unitName,
                unitFactorMicros: line.unitFactorMicros,
                quantityMicros: line.quantityMicros,
                ratePaisa: line.ratePaisa,
              ),
            );
      }
      await _audit('purchase_order', id, 'created', draft.notes);
    });
    return id;
  }

  /// This posts only goods actually received. A linked order's outstanding quantity is enforced.
  Future<String> postReceipt(
    PurchaseReceiptDraft draft, {
    required String idempotencyKey,
  }) async {
    _validateLines(draft.lines);
    if (draft.invoiceNumber.trim().isEmpty || draft.invoiceNumber.length > 80) {
      throw const PurchaseValidationException(
        'Invoice number is required (max 80 characters).',
      );
    }
    if (draft.freightPaisa < 0 ||
        draft.discountPaisa < 0 ||
        draft.cashPaidPaisa < 0 ||
        draft.advancesAppliedPaisa < 0) {
      throw const PurchaseValidationException('Amounts cannot be negative.');
    }
    final fingerprint = jsonEncode({
      'supplier': draft.supplierId,
      'invoice': draft.invoiceNumber.trim(),
      'freight': draft.freightPaisa,
      'discount': draft.discountPaisa,
      'cash': draft.cashPaidPaisa,
      'advance': draft.advancesAppliedPaisa,
      'order': draft.orderId,
      'dueDate': draft.dueDate?.toIso8601String(),
      'lines': draft.lines
          .map(
            (l) => [
              l.productId,
              l.unitName,
              l.unitFactorMicros,
              l.quantityMicros,
              l.ratePaisa,
              l.discountPaisa,
            ],
          )
          .toList(),
    });
    final receiptId = _id('receipt');
    await db.transaction(() async {
      final previous = await (db.select(
        db.idempotencyRecords,
      )..where((e) => e.key.equals(idempotencyKey))).getSingleOrNull();
      if (previous != null) {
        if (previous.operation != 'purchase_receipt' ||
            previous.fingerprint != fingerprint) {
          throw const PurchaseValidationException(
            'Idempotency key was already used for a different transaction.',
          );
        }
        return;
      }
      await _requireSupplier(draft.supplierId);
      if (draft.orderId != null) {
        final order = await (db.select(
          db.purchaseOrders,
        )..where((row) => row.id.equals(draft.orderId!))).getSingleOrNull();
        if (order == null || order.supplierId != draft.supplierId) {
          throw const PurchaseValidationException(
            'Purchase order does not belong to this supplier.',
          );
        }
      }
      final grossLines = <int>[];
      for (final line in draft.lines) {
        await _requireProduct(line.productId);
        if (draft.orderId != null) await _checkOrderLine(draft.orderId!, line);
        final gross = _round(
          BigInt.from(line.quantityMicros) * BigInt.from(line.ratePaisa),
          _scale,
        );
        if (line.discountPaisa > gross) {
          throw const PurchaseValidationException(
            'Line discount cannot exceed its value.',
          );
        }
        grossLines.add(gross - line.discountPaisa);
      }
      final netMerchandise = grossLines.fold<int>(0, (a, b) => a + b);
      if (draft.discountPaisa > netMerchandise) {
        throw const PurchaseValidationException(
          'Invoice discount cannot exceed merchandise value.',
        );
      }
      final total = netMerchandise - draft.discountPaisa + draft.freightPaisa;
      if (draft.cashPaidPaisa + draft.advancesAppliedPaisa > total) {
        throw const PurchaseValidationException(
          'Cash and applied advance cannot exceed invoice total.',
        );
      }
      final advanceBalance = await _supplierAdvanceBalance(draft.supplierId);
      if (draft.advancesAppliedPaisa > advanceBalance) {
        throw const PurchaseValidationException(
          'Applied supplier advance exceeds the available advance.',
        );
      }
      final allocations = _allocate(grossLines, draft.freightPaisa);
      final headerDiscounts = _allocate(grossLines, draft.discountPaisa);
      await db
          .into(db.purchaseReceipts)
          .insert(
            PurchaseReceiptsCompanion.insert(
              id: receiptId,
              supplierId: draft.supplierId,
              orderId: Value(draft.orderId),
              invoiceNumber: draft.invoiceNumber.trim(),
              totalPaisa: total,
              freightPaisa: draft.freightPaisa,
              discountPaisa: draft.discountPaisa,
              cashPaidPaisa: draft.cashPaidPaisa,
              advancesAppliedPaisa: draft.advancesAppliedPaisa,
              receivedAt: DateTime.now().toUtc(),
              dueDate: Value(
                total > draft.cashPaidPaisa + draft.advancesAppliedPaisa
                    ? draft.dueDate
                    : null,
              ),
            ),
          );
      final productNet = <String, int>{};
      final productQty = <String, int>{};
      for (var i = 0; i < draft.lines.length; i++) {
        final line = draft.lines[i];
        final baseQty = _round(
          BigInt.from(line.quantityMicros) * BigInt.from(line.unitFactorMicros),
          _scale,
        );
        final lineDiscount = line.discountPaisa + headerDiscounts[i];
        final capitalized = grossLines[i] - headerDiscounts[i] + allocations[i];
        await db
            .into(db.purchaseReceiptItems)
            .insert(
              PurchaseReceiptItemsCompanion.insert(
                id: _id('ri'),
                receiptId: receiptId,
                productId: line.productId,
                unitName: line.unitName,
                unitFactorMicros: line.unitFactorMicros,
                quantityMicros: line.quantityMicros,
                baseQuantityMicros: baseQty,
                ratePaisa: line.ratePaisa,
                discountPaisa: lineDiscount,
                freightAllocatedPaisa: allocations[i],
                capitalizedCostPaisa: capitalized,
              ),
            );
        productQty.update(
          line.productId,
          (q) => q + baseQty,
          ifAbsent: () => baseQty,
        );
        productNet.update(
          line.productId,
          (v) => v + capitalized,
          ifAbsent: () => capitalized,
        );
        if (draft.orderId != null) await _addOrderReceipt(draft.orderId!, line);
      }
      final payable = total - draft.cashPaidPaisa - draft.advancesAppliedPaisa;
      await db
          .into(db.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: _id('sl'),
              supplierId: draft.supplierId,
              sourceType: 'purchase_receipt',
              sourceId: receiptId,
              payableDeltaPaisa: Value(payable),
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      if (draft.advancesAppliedPaisa > 0) {
        await db
            .into(db.supplierLedgerEntries)
            .insert(
              SupplierLedgerEntriesCompanion.insert(
                id: _id('sl'),
                supplierId: draft.supplierId,
                sourceType: 'advance_applied',
                sourceId: receiptId,
                advanceDeltaPaisa: Value(-draft.advancesAppliedPaisa),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
      }
      final journalId = _id('journal');
      await _journal(journalId, 'purchase_receipt', receiptId, [
        _entry('inventory', debit: total),
        if (draft.cashPaidPaisa > 0)
          _entry('cash', credit: draft.cashPaidPaisa),
        if (draft.advancesAppliedPaisa > 0)
          _entry('supplier_advances', credit: draft.advancesAppliedPaisa),
        if (payable > 0) _entry('supplier_payables', credit: payable),
      ]);
      for (final productId in productQty.keys) {
        final prior = await _balance(productId);
        final qty = productQty[productId]!;
        final cost = productNet[productId]!;
        final newQty = prior.$1 + qty;
        final newValue = prior.$2 + cost;
        await _movement(
          productId,
          'purchase_receipt',
          receiptId,
          qty,
          cost,
          newQty == 0
              ? 0
              : _round(
                  BigInt.from(newValue) * _moneyScale,
                  BigInt.from(newQty),
                ),
          null,
        );
      }
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'purchase_receipt',
              fingerprint: fingerprint,
              resultId: receiptId,
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _audit(
        'purchase_receipt',
        receiptId,
        'posted',
        'Local transaction recorded',
      );
    });
    final record = await (db.select(
      db.idempotencyRecords,
    )..where((e) => e.key.equals(idempotencyKey))).getSingle();
    return record.resultId;
  }

  Future<String> recordSupplierAdvance(
    String supplierId,
    int amountPaisa, {
    required String idempotencyKey,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw const PurchaseValidationException(
        'Advance must be greater than zero.',
      );
    }
    await db.transaction(() async {
      final previous = await (db.select(
        db.idempotencyRecords,
      )..where((e) => e.key.equals(idempotencyKey))).getSingleOrNull();
      if (previous != null) {
        if (previous.operation != 'supplier_advance' ||
            previous.fingerprint != '$supplierId:$amountPaisa') {
          throw const PurchaseValidationException('Idempotency key conflict.');
        }
        return;
      }
      await _requireSupplier(supplierId);
      final id = _id('advance');
      final now = DateTime.now().toUtc();
      await db
          .into(db.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: _id('sl'),
              supplierId: supplierId,
              sourceType: 'supplier_advance',
              sourceId: id,
              advanceDeltaPaisa: Value(amountPaisa),
              occurredAt: now,
            ),
          );
      await _journal(_id('journal'), 'supplier_advance', id, [
        _entry('supplier_advances', debit: amountPaisa),
        _entry('cash', credit: amountPaisa),
      ]);
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'supplier_advance',
              fingerprint: '$supplierId:$amountPaisa',
              resultId: id,
              occurredAt: now,
            ),
          );
      await _audit('supplier', supplierId, 'advance_recorded', note);
    });
    final record = await (db.select(
      db.idempotencyRecords,
    )..where((row) => row.key.equals(idempotencyKey))).getSingle();
    return record.resultId;
  }

  Future<String> recordSupplierPayment(
    String supplierId,
    int amountPaisa, {
    required String idempotencyKey,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw const PurchaseValidationException(
        'Payment must be greater than zero.',
      );
    }
    await db.transaction(() async {
      final previous = await (db.select(
        db.idempotencyRecords,
      )..where((e) => e.key.equals(idempotencyKey))).getSingleOrNull();
      if (previous != null) {
        if (previous.operation != 'supplier_payment' ||
            previous.fingerprint != '$supplierId:$amountPaisa') {
          throw const PurchaseValidationException('Idempotency key conflict.');
        }
        return;
      }
      await _requireSupplier(supplierId);
      final ledger = await (db.select(
        db.supplierLedgerEntries,
      )..where((e) => e.supplierId.equals(supplierId))).get();
      final payable = ledger.fold<int>(
        0,
        (sum, entry) => sum + entry.payableDeltaPaisa,
      );
      if (amountPaisa > payable) {
        throw const PurchaseValidationException(
          'Payment cannot exceed the amount payable. Record an advance separately.',
        );
      }
      final id = _id('supplier-payment');
      final now = DateTime.now().toUtc();
      await db
          .into(db.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: _id('sl'),
              supplierId: supplierId,
              sourceType: 'supplier_payment',
              sourceId: id,
              payableDeltaPaisa: Value(-amountPaisa),
              occurredAt: now,
            ),
          );
      await _clearDueDatesIfSettled(supplierId);
      await _journal(_id('journal'), 'supplier_payment', id, [
        _entry('supplier_payables', debit: amountPaisa),
        _entry('cash', credit: amountPaisa),
      ]);
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'supplier_payment',
              fingerprint: '$supplierId:$amountPaisa',
              resultId: id,
              occurredAt: now,
            ),
          );
      await _audit('supplier', supplierId, 'payment_recorded', note);
    });
    final record = await (db.select(
      db.idempotencyRecords,
    )..where((row) => row.key.equals(idempotencyKey))).getSingle();
    return record.resultId;
  }

  Future<void> reverseSupplierPayment(
    String entryId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw const PurchaseValidationException('A reversal reason is required.');
    }
    final fingerprint = '$entryId:${reason.trim()}';
    await db.transaction(() async {
      final previous = await (db.select(
        db.idempotencyRecords,
      )..where((row) => row.key.equals(idempotencyKey))).getSingleOrNull();
      if (previous != null) {
        if (previous.operation != 'supplier_payment_reversal' ||
            previous.fingerprint != fingerprint) {
          throw const PurchaseValidationException('Idempotency key conflict.');
        }
        return;
      }
      final journal =
          await (db.select(db.journalEntries)..where(
                (row) =>
                    (row.sourceType.equals('supplier_payment') |
                        row.sourceType.equals('supplier_advance')) &
                    row.sourceId.equals(entryId),
              ))
              .getSingleOrNull();
      if (journal == null) {
        throw const PurchaseValidationException('Supplier payment not found.');
      }
      final reversalSource = journal.sourceType == 'supplier_advance'
          ? 'supplier_advance_reversal'
          : 'supplier_payment_reversal';
      final existingReversal =
          await (db.select(db.journalEntries)..where(
                (row) =>
                    row.sourceType.equals(reversalSource) &
                    row.sourceId.equals(entryId),
              ))
              .getSingleOrNull();
      if (existingReversal != null) {
        throw const PurchaseValidationException(
          'This payment was already reversed.',
        );
      }
      final ledger =
          await (db.select(db.supplierLedgerEntries)..where(
                (row) =>
                    row.sourceType.equals(journal.sourceType) &
                    row.sourceId.equals(entryId),
              ))
              .getSingleOrNull();
      if (ledger == null) {
        throw const PurchaseValidationException(
          'Supplier payment ledger entry not found.',
        );
      }
      final originalLines = await (db.select(
        db.journalLines,
      )..where((row) => row.journalId.equals(journal.id))).get();
      final reversalId = _id('supplier-reversal');
      await _journal(
        _id('journal'),
        reversalSource,
        entryId,
        originalLines
            .map(
              (line) => _entry(
                line.accountCode,
                debit: line.creditPaisa,
                credit: line.debitPaisa,
              ),
            )
            .toList(),
        reversalOf: journal.id,
        reason: reason.trim(),
      );
      await db
          .into(db.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: _id('sl-reversal'),
              supplierId: ledger.supplierId,
              sourceType: reversalSource,
              sourceId: entryId,
              payableDeltaPaisa: Value(-ledger.payableDeltaPaisa),
              advanceDeltaPaisa: Value(-ledger.advanceDeltaPaisa),
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _clearDueDatesIfSettled(ledger.supplierId);
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'supplier_payment_reversal',
              fingerprint: fingerprint,
              resultId: reversalId,
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _audit('supplier_payment', entryId, 'reversed', reason.trim());
    });
  }

  Future<String> postPurchaseReturn({
    required String receiptId,
    required List<({String productId, int quantityMicros})> lines,
    required String reason,
    required String idempotencyKey,
    bool cashRefund = false,
  }) async {
    if (reason.trim().isEmpty ||
        lines.isEmpty ||
        lines.any((l) => l.quantityMicros <= 0)) {
      throw const PurchaseValidationException(
        'Return reason and positive quantities are required.',
      );
    }
    final id = _id('return');
    final fingerprint =
        '$receiptId:${reason.trim()}:${lines.map((l) => '${l.productId}/${l.quantityMicros}').join(',')}:$cashRefund';
    await db.transaction(() async {
      final previous = await (db.select(
        db.idempotencyRecords,
      )..where((e) => e.key.equals(idempotencyKey))).getSingleOrNull();
      if (previous != null) {
        if (previous.operation != 'purchase_return' ||
            previous.fingerprint != fingerprint) {
          throw const PurchaseValidationException('Idempotency key conflict.');
        }
        return;
      }
      final receipt = await (db.select(
        db.purchaseReceipts,
      )..where((r) => r.id.equals(receiptId))).getSingleOrNull();
      if (receipt == null) {
        throw const PurchaseValidationException('Purchase receipt not found.');
      }
      var credit = 0;
      var inventoryCost = 0;
      final returnRows =
          <
            ({
              String productId,
              int quantityMicros,
              int costPaisa,
              int averageCost,
            })
          >[];
      for (final line in lines) {
        final prior = await _balance(line.productId);
        if (prior.$1 < line.quantityMicros) {
          throw const PurchaseValidationException(
            'Return exceeds available stock.',
          );
        }
        final cost = line.quantityMicros == prior.$1
            ? prior.$2
            : _round(
                BigInt.from(line.quantityMicros) * BigInt.from(prior.$3),
                _moneyScale,
              );
        final originalItems =
            await (db.select(db.purchaseReceiptItems)..where(
                  (i) =>
                      i.receiptId.equals(receiptId) &
                      i.productId.equals(line.productId),
                ))
                .get();
        final originalQty = originalItems.fold<int>(
          0,
          (a, i) => a + i.baseQuantityMicros,
        );
        final originalCost = originalItems.fold<int>(
          0,
          (a, i) => a + i.capitalizedCostPaisa,
        );
        final priorReturnHeaders = await (db.select(
          db.purchaseReturns,
        )..where((row) => row.receiptId.equals(receiptId))).get();
        final priorReturnIds = priorReturnHeaders.map((row) => row.id).toList();
        final previousReturns = priorReturnIds.isEmpty
            ? <PurchaseReturnItem>[]
            : await (db.select(db.purchaseReturnItems)..where(
                    (item) =>
                        item.productId.equals(line.productId) &
                        item.returnId.isIn(priorReturnIds),
                  ))
                  .get();
        final returnedBefore = previousReturns.fold<int>(
          0,
          (sum, item) => sum + item.quantityMicros,
        );
        if (originalQty - returnedBefore < line.quantityMicros) {
          throw const PurchaseValidationException(
            'Return exceeds the quantity on the original receipt.',
          );
        }
        final creditPart = _round(
          BigInt.from(line.quantityMicros) *
              BigInt.from(originalCost) *
              _moneyScale,
          BigInt.from(originalQty) * _moneyScale,
        );
        credit += creditPart;
        inventoryCost += cost;
        returnRows.add((
          productId: line.productId,
          quantityMicros: line.quantityMicros,
          costPaisa: cost,
          averageCost: prior.$3,
        ));
      }
      await db
          .into(db.purchaseReturns)
          .insert(
            PurchaseReturnsCompanion.insert(
              id: id,
              supplierId: receipt.supplierId,
              receiptId: receiptId,
              reason: reason.trim(),
              creditPaisa: credit,
              cashRefund: Value(cashRefund),
              returnedAt: DateTime.now().toUtc(),
            ),
          );
      for (final row in returnRows) {
        await db
            .into(db.purchaseReturnItems)
            .insert(
              PurchaseReturnItemsCompanion.insert(
                id: _id('rti'),
                returnId: id,
                productId: row.productId,
                quantityMicros: row.quantityMicros,
                costPaisa: row.costPaisa,
              ),
            );
        await _movement(
          row.productId,
          'purchase_return',
          id,
          -row.quantityMicros,
          -row.costPaisa,
          row.averageCost,
          reason.trim(),
        );
      }
      final variance = credit - inventoryCost;
      if (!cashRefund) {
        final supplierEntries = await (db.select(
          db.supplierLedgerEntries,
        )..where((entry) => entry.supplierId.equals(receipt.supplierId))).get();
        final payable = supplierEntries.fold<int>(
          0,
          (sum, entry) => sum + entry.payableDeltaPaisa,
        );
        if (credit > payable) {
          throw const PurchaseValidationException(
            'Supplier credit exceeds the payable balance. Record a cash refund for paid purchases.',
          );
        }
      }
      await db
          .into(db.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: _id('sl'),
              supplierId: receipt.supplierId,
              sourceType: 'purchase_return',
              sourceId: id,
              payableDeltaPaisa: Value(cashRefund ? 0 : -credit),
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _clearDueDatesIfSettled(receipt.supplierId);
      await _journal(_id('journal'), 'purchase_return', id, [
        if (cashRefund)
          _entry('cash', debit: credit)
        else
          _entry('supplier_payables', debit: credit),
        if (inventoryCost > 0) _entry('inventory', credit: inventoryCost),
        if (variance > 0) _entry('purchase_cost_variance', credit: variance),
        if (variance < 0) _entry('purchase_cost_variance', debit: -variance),
      ]);
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'purchase_return',
              fingerprint: fingerprint,
              resultId: id,
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _audit('purchase_return', id, 'posted', reason);
    });
    return id;
  }

  Future<String> adjustStock({
    required String productId,
    required int quantityDeltaMicros,
    required String reason,
    required String idempotencyKey,
    bool damaged = false,
    int? unitCostPaisa,
  }) async {
    if (quantityDeltaMicros == 0 || reason.trim().isEmpty) {
      throw const PurchaseValidationException(
        'A non-zero adjustment and reason are required.',
      );
    }
    final id = _id('adjustment');
    final fingerprint =
        '$productId:$quantityDeltaMicros:${reason.trim()}:$damaged:$unitCostPaisa';
    await db.transaction(() async {
      final priorKey = await (db.select(
        db.idempotencyRecords,
      )..where((e) => e.key.equals(idempotencyKey))).getSingleOrNull();
      if (priorKey != null) {
        if (priorKey.operation != 'stock_adjustment' ||
            priorKey.fingerprint != fingerprint) {
          throw const PurchaseValidationException('Idempotency key conflict.');
        }
        return;
      }
      await _requireProduct(productId);
      final balance = await _balance(productId);
      if (damaged && quantityDeltaMicros > 0) {
        throw const PurchaseValidationException(
          'Damaged stock write-offs must reduce stock.',
        );
      }
      final nextQty = balance.$1 + quantityDeltaMicros;
      if (nextQty < 0) {
        throw const PurchaseValidationException(
          'Stock cannot become negative.',
        );
      }
      if (quantityDeltaMicros > 0 &&
          balance.$1 == 0 &&
          (unitCostPaisa == null || unitCostPaisa < 0)) {
        throw const PurchaseValidationException(
          'Enter a unit cost when adding counted stock to an empty balance.',
        );
      }
      final averageCost = balance.$1 == 0 && unitCostPaisa != null
          ? unitCostPaisa * quantityScale
          : balance.$3;
      final value = quantityDeltaMicros > 0
          ? _round(
              BigInt.from(quantityDeltaMicros) * BigInt.from(averageCost),
              _moneyScale,
            )
          : (nextQty == 0
                ? -balance.$2
                : -_round(
                    BigInt.from(-quantityDeltaMicros) * BigInt.from(balance.$3),
                    _moneyScale,
                  ));
      await db
          .into(db.stockAdjustments)
          .insert(
            StockAdjustmentsCompanion.insert(
              id: id,
              reason: reason.trim(),
              adjustedAt: DateTime.now().toUtc(),
            ),
          );
      await db
          .into(db.stockAdjustmentItems)
          .insert(
            StockAdjustmentItemsCompanion.insert(
              id: _id('ai'),
              adjustmentId: id,
              productId: productId,
              quantityDeltaMicros: quantityDeltaMicros,
              valueDeltaPaisa: value,
            ),
          );
      await _movement(
        productId,
        damaged ? 'damaged_stock' : 'stock_adjustment',
        id,
        quantityDeltaMicros,
        value,
        nextQty == 0
            ? 0
            : _round(
                BigInt.from(balance.$2 + value) * _moneyScale,
                BigInt.from(nextQty),
              ),
        reason.trim(),
      );
      if (value >= 0) {
        await _journal(_id('journal'), 'stock_adjustment', id, [
          _entry('inventory', debit: value),
          _entry(
            damaged ? 'inventory_loss' : 'stock_adjustment',
            credit: value,
          ),
        ]);
      } else {
        await _journal(_id('journal'), 'stock_adjustment', id, [
          _entry('inventory', credit: -value),
          _entry(
            damaged ? 'inventory_loss' : 'stock_adjustment',
            debit: -value,
          ),
        ]);
      }
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'stock_adjustment',
              fingerprint: fingerprint,
              resultId: id,
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _audit('stock_adjustment', id, 'posted', reason);
    });
    return id;
  }

  Future<void> reverseReceipt(
    String receiptId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw const PurchaseValidationException('A reversal reason is required.');
    }
    await db.transaction(() async {
      final key = await (db.select(
        db.idempotencyRecords,
      )..where((e) => e.key.equals(idempotencyKey))).getSingleOrNull();
      if (key != null) {
        if (key.operation != 'purchase_reversal' ||
            key.fingerprint != receiptId) {
          throw const PurchaseValidationException('Idempotency key conflict.');
        }
        return;
      }
      final receipt = await (db.select(
        db.purchaseReceipts,
      )..where((r) => r.id.equals(receiptId))).getSingleOrNull();
      if (receipt == null) {
        throw const PurchaseValidationException('Receipt not found.');
      }
      final rows =
          await (db.select(db.stockMovements)..where(
                (m) =>
                    m.sourceType.equals('purchase_receipt') &
                    m.sourceId.equals(receiptId),
              ))
              .get();
      for (final movement in rows) {
        final later =
            await (db.select(db.stockMovements)..where(
                  (m) =>
                      m.productId.equals(movement.productId) &
                      m.sequence.isBiggerThanValue(movement.sequence),
                ))
                .get();
        if (later.isNotEmpty) {
          throw const PurchaseValidationException(
            'Cannot reverse: later stock movements exist. Use a corrective stock adjustment.',
          );
        }
        final before = await _balance(movement.productId);
        final remainingQuantity = before.$1 - movement.quantityDeltaMicros;
        final remainingValue = before.$2 - movement.valueDeltaPaisa;
        final remainingAverage = remainingQuantity == 0
            ? 0
            : _round(
                BigInt.from(remainingValue) * _moneyScale,
                BigInt.from(remainingQuantity),
              );
        await _movement(
          movement.productId,
          'purchase_reversal',
          receiptId,
          -movement.quantityDeltaMicros,
          -movement.valueDeltaPaisa,
          remainingAverage,
          reason.trim(),
        );
      }
      final originalJournal =
          await (db.select(db.journalEntries)..where(
                (e) =>
                    e.sourceType.equals('purchase_receipt') &
                    e.sourceId.equals(receiptId),
              ))
              .getSingle();
      final originalLines = await (db.select(
        db.journalLines,
      )..where((l) => l.journalId.equals(originalJournal.id))).get();
      await _journal(
        _id('journal'),
        'purchase_reversal',
        receiptId,
        originalLines
            .map(
              (l) => _entry(
                l.accountCode,
                debit: l.creditPaisa,
                credit: l.debitPaisa,
              ),
            )
            .toList(),
        reversalOf: originalJournal.id,
        reason: reason.trim(),
      );
      await db
          .into(db.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: _id('sl'),
              supplierId: receipt.supplierId,
              sourceType: 'purchase_reversal',
              sourceId: receiptId,
              payableDeltaPaisa: Value(
                -(receipt.totalPaisa -
                    receipt.cashPaidPaisa -
                    receipt.advancesAppliedPaisa),
              ),
              advanceDeltaPaisa: Value(receipt.advancesAppliedPaisa),
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _clearDueDatesIfSettled(receipt.supplierId);
      await db
          .into(db.idempotencyRecords)
          .insert(
            IdempotencyRecordsCompanion.insert(
              key: idempotencyKey,
              operation: 'purchase_reversal',
              fingerprint: receiptId,
              resultId: receiptId,
              occurredAt: DateTime.now().toUtc(),
            ),
          );
      await _audit('purchase_receipt', receiptId, 'reversed', reason.trim());
    });
  }

  Future<bool> verifyReconciliation() async {
    final inventory = await (db.select(
      db.journalLines,
    )..where((l) => l.accountCode.equals('inventory'))).get();
    final journalValue = inventory.fold<int>(
      0,
      (s, l) => s + l.debitPaisa - l.creditPaisa,
    );
    final movements = await db.select(db.stockMovements).get();
    final movementValue = movements.fold<int>(
      0,
      (s, m) => s + m.valueDeltaPaisa,
    );
    final journals = await db.select(db.journalEntries).get();
    for (final journal in journals) {
      final lines = await (db.select(
        db.journalLines,
      )..where((l) => l.journalId.equals(journal.id))).get();
      if (lines.fold<int>(0, (s, l) => s + l.debitPaisa) !=
          lines.fold<int>(0, (s, l) => s + l.creditPaisa)) {
        return false;
      }
    }
    final payableLines = await (db.select(
      db.journalLines,
    )..where((line) => line.accountCode.equals('supplier_payables'))).get();
    final advanceLines = await (db.select(
      db.journalLines,
    )..where((line) => line.accountCode.equals('supplier_advances'))).get();
    final journalPayable = payableLines.fold<int>(
      0,
      (sum, line) => sum + line.creditPaisa - line.debitPaisa,
    );
    final journalAdvance = advanceLines.fold<int>(
      0,
      (sum, line) => sum + line.debitPaisa - line.creditPaisa,
    );
    final supplierEntries = await db.select(db.supplierLedgerEntries).get();
    final supplierPayable = supplierEntries.fold<int>(
      0,
      (sum, entry) => sum + entry.payableDeltaPaisa,
    );
    final supplierAdvance = supplierEntries.fold<int>(
      0,
      (sum, entry) => sum + entry.advanceDeltaPaisa,
    );
    return movementValue == journalValue &&
        journalPayable == supplierPayable &&
        journalAdvance == supplierAdvance;
  }

  Future<int> _supplierAdvanceBalance(String supplier) async =>
      (await (db.select(
        db.supplierLedgerEntries,
      )..where((e) => e.supplierId.equals(supplier))).get()).fold<int>(
        0,
        (sum, e) => sum + e.advanceDeltaPaisa,
      );

  Future<void> _clearDueDatesIfSettled(String supplierId) async {
    final entries = await (db.select(
      db.supplierLedgerEntries,
    )..where((entry) => entry.supplierId.equals(supplierId))).get();
    final payable = entries.fold<int>(
      0,
      (sum, entry) => sum + entry.payableDeltaPaisa,
    );
    if (payable > 0) return;
    await (db.update(db.purchaseReceipts)
          ..where((receipt) => receipt.supplierId.equals(supplierId)))
        .write(const PurchaseReceiptsCompanion(dueDate: Value(null)));
  }

  Future<void> _requireSupplier(String id) async {
    if (await (db.select(
          db.suppliers,
        )..where((s) => s.id.equals(id))).getSingleOrNull() ==
        null) {
      throw const PurchaseValidationException('Select an existing supplier.');
    }
  }

  Future<Product> _requireProduct(String id) async {
    final product = await (db.select(
      db.products,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    if (product == null) {
      throw const PurchaseValidationException('Select an existing product.');
    }
    if (product.isService) {
      throw const PurchaseValidationException(
        'Service items do not use stock. Select a stocked product instead.',
      );
    }
    return product;
  }

  Future<(int, int, int)> _balance(String productId) async {
    final rows = await (db.select(
      db.stockMovements,
    )..where((m) => m.productId.equals(productId))).get();
    final quantity = rows.fold<int>(0, (a, m) => a + m.quantityDeltaMicros);
    final value = rows.fold<int>(0, (a, m) => a + m.valueDeltaPaisa);
    return (
      quantity,
      value,
      quantity <= 0
          ? 0
          : _round(BigInt.from(value) * _moneyScale, BigInt.from(quantity)),
    );
  }

  Future<void> _movement(
    String productId,
    String sourceType,
    String sourceId,
    int quantity,
    int value,
    int average,
    String? reason,
  ) async => db
      .into(db.stockMovements)
      .insert(
        StockMovementsCompanion.insert(
          id: _id('sm'),
          productId: productId,
          sourceType: sourceType,
          sourceId: sourceId,
          sourceLineId: Value(productId),
          quantityDeltaMicros: quantity,
          valueDeltaPaisa: value,
          averageCostPaisaPerUnitMicros: average,
          reason: Value(reason),
          occurredAt: DateTime.now().toUtc(),
        ),
      );
  Future<void> _journal(
    String id,
    String sourceType,
    String sourceId,
    List<_JournalLine> lines, {
    String? reversalOf,
    String? reason,
  }) async {
    final debit = lines.fold<int>(0, (sum, line) => sum + line.debit);
    final credit = lines.fold<int>(0, (sum, line) => sum + line.credit);
    if (debit != credit ||
        lines.length < 2 ||
        lines.any(
          (l) => l.debit < 0 || l.credit < 0 || (l.debit > 0 && l.credit > 0),
        )) {
      throw const PurchaseValidationException('Journal is not balanced.');
    }
    await db
        .into(db.journalEntries)
        .insert(
          JournalEntriesCompanion.insert(
            id: id,
            sourceType: sourceType,
            sourceId: sourceId,
            reversalOfId: Value(reversalOf),
            reason: Value(reason),
            occurredAt: DateTime.now().toUtc(),
          ),
        );
    for (final line in lines) {
      await db
          .into(db.journalLines)
          .insert(
            JournalLinesCompanion.insert(
              id: _id('jl'),
              journalId: id,
              accountCode: line.account,
              debitPaisa: Value(line.debit),
              creditPaisa: Value(line.credit),
            ),
          );
    }
  }

  Future<void> _audit(
    String type,
    String id,
    String action,
    String? reason,
  ) async => db
      .into(db.auditEvents)
      .insert(
        AuditEventsCompanion.insert(
          id: _id('audit'),
          entityType: type,
          entityId: id,
          action: action,
          reason: Value(reason),
          snapshotJson: const Value(null),
          occurredAt: DateTime.now().toUtc(),
        ),
      );
  Future<void> _checkOrderLine(String orderId, PurchaseLineDraft line) async {
    final items =
        await (db.select(db.purchaseOrderItems)..where(
              (i) =>
                  i.orderId.equals(orderId) &
                  i.productId.equals(line.productId) &
                  i.unitName.equals(line.unitName),
            ))
            .get();
    if (items.isEmpty) {
      throw const PurchaseValidationException(
        'Received product/unit is not on this order.',
      );
    }
    final item = items.first;
    if (item.unitFactorMicros != line.unitFactorMicros ||
        item.receivedQuantityMicros + line.quantityMicros >
            item.quantityMicros) {
      throw const PurchaseValidationException(
        'Received quantity exceeds the outstanding ordered amount.',
      );
    }
  }

  Future<void> _addOrderReceipt(String orderId, PurchaseLineDraft line) async {
    final item =
        (await (db.select(db.purchaseOrderItems)..where(
                  (i) =>
                      i.orderId.equals(orderId) &
                      i.productId.equals(line.productId) &
                      i.unitName.equals(line.unitName),
                ))
                .get())
            .first;
    await (db.update(
      db.purchaseOrderItems,
    )..where((i) => i.id.equals(item.id))).write(
      PurchaseOrderItemsCompanion(
        receivedQuantityMicros: Value(
          item.receivedQuantityMicros + line.quantityMicros,
        ),
      ),
    );
    final items = await (db.select(
      db.purchaseOrderItems,
    )..where((i) => i.orderId.equals(orderId))).get();
    final done = items.every(
      (i) => i.receivedQuantityMicros >= i.quantityMicros,
    );
    await (db.update(
      db.purchaseOrders,
    )..where((o) => o.id.equals(orderId))).write(
      PurchaseOrdersCompanion(
        status: Value(done ? 'received' : 'partially_received'),
      ),
    );
  }

  void _validateLines(List<PurchaseLineDraft> lines) {
    if (lines.isEmpty) {
      throw const PurchaseValidationException('Add at least one product.');
    }
    final unique = <String>{};
    for (final line in lines) {
      if (!unique.add(
        '${line.productId}:${line.unitName.trim().toLowerCase()}',
      )) {
        throw const PurchaseValidationException(
          'Combine duplicate product and unit lines before posting.',
        );
      }
      if (line.quantityMicros <= 0 ||
          line.unitFactorMicros <= 0 ||
          line.ratePaisa < 0 ||
          line.discountPaisa < 0 ||
          line.unitName.trim().isEmpty) {
        throw const PurchaseValidationException(
          'Check purchase quantities, units and rates.',
        );
      }
    }
  }
}

class _JournalLine {
  const _JournalLine(this.account, this.debit, this.credit);
  final String account;
  final int debit;
  final int credit;
}

_JournalLine _entry(String account, {int debit = 0, int credit = 0}) =>
    _JournalLine(account, debit, credit);
int _round(BigInt numerator, BigInt denominator) =>
    ((numerator + denominator ~/ BigInt.two) ~/ denominator).toInt();
List<int> _allocate(List<int> weights, int total) {
  if (weights.isEmpty) return const [];
  var basis = weights.fold<int>(0, (a, b) => a + b);
  final actual = basis == 0 ? List<int>.filled(weights.length, 1) : weights;
  if (basis == 0) basis = weights.length;
  final allocated = actual
      .map(
        (w) =>
            (BigInt.from(total) * BigInt.from(w) ~/ BigInt.from(basis)).toInt(),
      )
      .toList();
  var remainder = total - allocated.fold<int>(0, (a, b) => a + b);
  for (var i = 0; remainder > 0; i = (i + 1) % allocated.length) {
    allocated[i]++;
    remainder--;
  }
  return allocated;
}

String? _clean(String? value) {
  final v = value?.trim();
  return v == null || v.isEmpty ? null : v;
}

String _id(String prefix) =>
    '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';
int _idCounter = 0;

class PurchaseValidationException implements Exception {
  const PurchaseValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}
