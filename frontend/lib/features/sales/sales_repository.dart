import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../customers/customer_repository.dart';

final salesRepositoryProvider = Provider<SalesRepository>(
  (ref) => SalesRepository(ref.watch(localDatabaseProvider)),
);
final salesOrdersProvider = StreamProvider<List<SalesOrder>>((ref) {
  ref.keepAlive();
  return ref.watch(salesRepositoryProvider).watchOrders();
});
final salesInvoicesProvider = StreamProvider<List<SalesInvoice>>((ref) {
  ref.keepAlive();
  return ref.watch(salesRepositoryProvider).watchInvoices();
});

/// Paged invoice list for list screens. `limit` grows by 50 on scroll so a
/// 10M+ row workspace never loads the whole invoice table into memory.
final salesInvoicesPageProvider =
    StreamProvider.family<List<SalesInvoice>, int>(
      (ref, limit) =>
          ref.watch(salesRepositoryProvider).watchInvoices(limit: limit),
    );
final customerSalesLedgerProvider =
    StreamProvider.family<List<CustomerLedgerEntry>, String>(
      (ref, id) => ref.watch(salesRepositoryProvider).watchCustomerLedger(id),
    );

final reversedSalesInvoiceIdsProvider = StreamProvider<Set<String>>((ref) {
  ref.keepAlive();
  final database = ref.watch(localDatabaseProvider);
  return (database.select(database.auditEvents)..where(
        (event) =>
            event.entityType.equals('sales_invoice') &
            event.action.equals('reversed'),
      ))
      .watch()
      .map((events) => events.map((event) => event.entityId).toSet());
});

class SalesLineDraft {
  const SalesLineDraft({
    required this.productId,
    required this.unitName,
    required this.unitFactorMicros,
    required this.quantityMicros,
    this.ratePaisa,
    this.discountPaisa = 0,
    this.customTag,
    this.customFields = const {},
    this.serialOrImei,
  });
  final String productId;
  final String unitName;
  final int unitFactorMicros;
  final int quantityMicros;
  final int? ratePaisa;
  final int discountPaisa;
  final String? customTag;
  final Map<String, String> customFields;

  /// Serial number / IMEI captured for this sale line (Mobile / Electronics).
  final String? serialOrImei;
}

class SalesOrderDraft {
  const SalesOrderDraft({
    required this.customerId,
    required this.lines,
    this.discountPaisa = 0,
    this.advancePaisa = 0,
    this.notes,
    this.isDraft = false,
  });
  final String customerId;
  final List<SalesLineDraft> lines;
  final int discountPaisa;
  final int advancePaisa;
  final String? notes;
  final bool isDraft;
}

class DeliveryDraft {
  const DeliveryDraft({
    required this.orderId,
    required this.quantitiesByOrderItem,
    this.cashReceivedPaisa = 0,
    this.digitalReceivedPaisa = 0,
    this.digitalMethod,
    this.deliveryPerson,
    this.notes,
    this.dueDate,
  });
  final String orderId;
  final Map<String, int> quantitiesByOrderItem;

  /// Physical cash handed over at the counter.
  final int cashReceivedPaisa;

  /// Split-payment part received on JazzCash / EasyPaisa / bank.
  final int digitalReceivedPaisa;

  /// `jazzcash`, `easypaisa` or `bank` when [digitalReceivedPaisa] is set.
  final String? digitalMethod;
  final String? deliveryPerson;
  final String? notes;
  final DateTime? dueDate;
}

class SalesReturnLineDraft {
  const SalesReturnLineDraft({
    required this.invoiceItemId,
    required this.quantityMicros,
  });
  final String invoiceItemId;
  final int quantityMicros;
}

class SalesValidationException implements Exception {
  const SalesValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SalesRepository {
  SalesRepository(this.db);
  final LocalDatabase db;
  static const _moneyScale = 1000000000000;

  Stream<List<SalesOrder>> watchOrders({int? limit}) {
    final query = db.select(db.salesOrders)
      ..orderBy([(o) => OrderingTerm.desc(o.orderedAt)]);
    if (limit != null) query.limit(limit);
    return query.watch();
  }

  Stream<List<CustomerLedgerEntry>> watchCustomerLedger(
    String customerId, {
    int? limit,
  }) {
    final query = db.select(db.customerLedgerEntries)
      ..where((entry) => entry.customerId.equals(customerId))
      ..orderBy([(entry) => OrderingTerm.desc(entry.occurredAt)]);
    if (limit != null) query.limit(limit);
    return query.watch();
  }

  Stream<List<SalesInvoice>> watchInvoices({int? limit}) {
    final query = db.select(db.salesInvoices)
      ..orderBy([(i) => OrderingTerm.desc(i.invoicedAt)]);
    if (limit != null) query.limit(limit);
    return query.watch();
  }

  Future<List<SalesOrderItem>> orderItems(String orderId) => (db.select(
    db.salesOrderItems,
  )..where((i) => i.orderId.equals(orderId))).get();
  Future<Customer?> customer(String customerId) => (db.select(
    db.customers,
  )..where((c) => c.id.equals(customerId))).getSingleOrNull();
  Future<int> outstandingFor(String customerId) =>
      _customerReceivable(customerId);
  Future<int> advanceFor(String customerId) => _customerAdvance(customerId);
  Future<List<SalesInvoiceItem>> invoiceItems(String invoiceId) => (db.select(
    db.salesInvoiceItems,
  )..where((i) => i.invoiceId.equals(invoiceId))).get();
  Future<int> balanceBeforeInvoice(
    String customerId,
    DateTime invoicedAt,
  ) async =>
      (await (db.select(db.customerLedgerEntries)..where(
                (entry) =>
                    entry.customerId.equals(customerId) &
                    entry.occurredAt.isSmallerThanValue(invoicedAt),
              ))
              .get())
          .fold<int>(
            0,
            (balance, entry) => balance + entry.receivableDeltaPaisa,
          );
  Future<int> paidForInvoice(String invoiceId) async {
    final invoice = await (db.select(
      db.salesInvoices,
    )..where((row) => row.id.equals(invoiceId))).getSingle();
    final allocations = await (db.select(
      db.paymentAllocations,
    )..where((row) => row.invoiceId.equals(invoiceId))).get();
    return invoice.cashReceivedPaisa +
        invoice.advanceAppliedPaisa +
        allocations.fold<int>(
          0,
          (amount, allocation) => amount + allocation.amountPaisa,
        );
  }

  Future<int> advanceForOrder(String orderId) async =>
      (await (db.select(db.customerLedgerEntries)..where(
                (entry) =>
                    entry.sourceType.equals('customer_advance') &
                    entry.sourceId.equals(orderId),
              ))
              .get())
          .fold<int>(0, (amount, entry) => amount + entry.advanceDeltaPaisa);

  Future<String> createOrder(
    SalesOrderDraft draft, {
    required String idempotencyKey,
  }) async {
    _validateLines(draft.lines);
    if (draft.discountPaisa < 0 || draft.advancePaisa < 0) {
      throw const SalesValidationException('Amounts cannot be negative.');
    }
    final normalized = <({SalesLineDraft line, int rate, int? minimum})>[];
    final customerRepo = CustomerRepository(db);
    for (final line in draft.lines) {
      final quote = await customerRepo.resolvePrice(
        customerId: draft.customerId,
        productId: line.productId,
        unitName: line.unitName,
      );
      normalized.add((
        line: line,
        rate: line.ratePaisa ?? quote.pricePaisa,
        minimum: quote.minimumPricePaisa,
      ));
    }
    final gross = normalized.fold<int>(
      0,
      (sum, row) =>
          sum +
          _round(
            BigInt.from(row.line.quantityMicros) * BigInt.from(row.rate),
            BigInt.from(quantityScale),
          ),
    );
    final lineDiscount = normalized.fold<int>(
      0,
      (s, row) => s + row.line.discountPaisa,
    );
    if (lineDiscount + draft.discountPaisa > gross) {
      throw const SalesValidationException('Discount exceeds order value.');
    }
    final total = gross - lineDiscount - draft.discountPaisa;
    if (draft.advancePaisa > total) {
      throw const SalesValidationException('Advance exceeds order value.');
    }
    for (final row in normalized) {
      final lineGross = _round(
        BigInt.from(row.line.quantityMicros) * BigInt.from(row.rate),
        BigInt.from(quantityScale),
      );
      if (row.line.discountPaisa > lineGross) {
        throw const SalesValidationException(
          'Line discount exceeds its value.',
        );
      }
    }
    final fingerprint = jsonEncode({
      'customer': draft.customerId,
      'discount': draft.discountPaisa,
      'advance': draft.advancePaisa,
      'draft': draft.isDraft,
      'lines': normalized
          .map(
            (row) => [
              row.line.productId,
              row.line.unitName,
              row.line.unitFactorMicros,
              row.line.quantityMicros,
              row.rate,
              row.line.discountPaisa,
              row.line.customTag,
              Map.fromEntries(
                row.line.customFields.entries.toList()
                  ..sort((a, b) => a.key.compareTo(b.key)),
              ),
            ],
          )
          .toList(),
    });
    final id = _id('so');
    await db.transaction(() async {
      final previous = await _idempotent(
        idempotencyKey,
        'sales_order',
        fingerprint,
      );
      if (previous != null) return;
      final customer = await _customer(draft.customerId);
      await db
          .into(db.salesOrders)
          .insert(
            SalesOrdersCompanion.insert(
              id: id,
              number: _number('SO'),
              customerId: customer.id,
              status: Value(draft.isDraft ? 'draft' : 'confirmed'),
              discountPaisa: Value(draft.discountPaisa),
              notes: Value(_clean(draft.notes)),
              orderedAt: DateTime.now().toUtc(),
            ),
          );
      final discounts = _allocate(
        normalized
            .map(
              (r) =>
                  _round(
                    BigInt.from(r.line.quantityMicros) * BigInt.from(r.rate),
                    BigInt.from(quantityScale),
                  ) -
                  r.line.discountPaisa,
            )
            .toList(),
        draft.discountPaisa,
      );
      for (var i = 0; i < normalized.length; i++) {
        final row = normalized[i];
        final line = row.line;
        final product = await _product(line.productId);
        if (line.unitFactorMicros != quantityScale) {
          final unit =
              await (db.select(db.productUnits)..where(
                    (u) =>
                        u.productId.equals(product.id) &
                        u.name.lower().equals(
                          line.unitName.trim().toLowerCase(),
                        ),
                  ))
                  .getSingleOrNull();
          if (unit == null || unit.baseUnitsMicros != line.unitFactorMicros) {
            throw const SalesValidationException(
              'Unit conversion does not match this product.',
            );
          }
        } else if (line.unitName.toLowerCase() !=
            product.baseUnit.toLowerCase()) {
          throw const SalesValidationException(
            'Base unit name does not match this product.',
          );
        }
        if (line.discountPaisa >
            _round(
              BigInt.from(line.quantityMicros) * BigInt.from(row.rate),
              BigInt.from(quantityScale),
            )) {
          throw const SalesValidationException(
            'Line discount exceeds its value.',
          );
        }
        await db
            .into(db.salesOrderItems)
            .insert(
              SalesOrderItemsCompanion.insert(
                id: _id('soi'),
                orderId: id,
                productId: product.id,
                unitName: line.unitName,
                unitFactorMicros: line.unitFactorMicros,
                quantityMicros: line.quantityMicros,
                ratePaisa: row.rate,
                discountPaisa: Value(line.discountPaisa + discounts[i]),
                minimumPricePaisa: Value(row.minimum),
                customTag: Value(
                  line.customTag == null
                      ? product.customTag
                      : _clean(line.customTag),
                ),
                customFieldsJson: Value(
                  jsonEncode(
                    line.customFields.isEmpty
                        ? _customFields(product.customFieldsJson)
                        : line.customFields,
                  ),
                ),
                serialOrImei: Value(
                  _clean(line.serialOrImei) ?? product.serialOrImei,
                ),
              ),
            );
      }
      if (draft.advancePaisa > 0) {
        await _journal(_id('j'), 'customer_advance', id, [
          _entry('cash', debit: draft.advancePaisa),
          _entry('customer_advances', credit: draft.advancePaisa),
        ]);
        await _customerLedger(
          customer.id,
          'customer_advance',
          id,
          advance: draft.advancePaisa,
        );
      }
      await _audit(
        'sales_order',
        id,
        draft.isDraft ? 'draft_saved' : 'confirmed',
        draft.notes,
      );
      await _saveIdempotency(idempotencyKey, 'sales_order', fingerprint, id);
    });
    return await _resultIdempotency(idempotencyKey, id);
  }

  Future<void> confirmOrder(
    String orderId, {
    required String idempotencyKey,
  }) async {
    await db.transaction(() async {
      final fingerprint = orderId;
      final prior = await _idempotent(
        idempotencyKey,
        'sales_order_confirmation',
        fingerprint,
      );
      if (prior != null) return;
      final order = await (db.select(
        db.salesOrders,
      )..where((o) => o.id.equals(orderId))).getSingleOrNull();
      if (order == null || order.status != 'draft') {
        throw const SalesValidationException(
          'Only draft orders can be confirmed.',
        );
      }
      await (db.update(db.salesOrders)..where((o) => o.id.equals(orderId)))
          .write(const SalesOrdersCompanion(status: Value('confirmed')));
      await _audit('sales_order', orderId, 'confirmed', null);
      await _saveIdempotency(
        idempotencyKey,
        'sales_order_confirmation',
        fingerprint,
        orderId,
      );
    });
  }

  Future<void> cancelOrder(
    String orderId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw const SalesValidationException(
        'A cancellation reason is required.',
      );
    }
    await db.transaction(() async {
      final fingerprint = '$orderId:${reason.trim()}';
      final prior = await _idempotent(
        idempotencyKey,
        'sales_order_cancellation',
        fingerprint,
      );
      if (prior != null) return;
      final order = await (db.select(
        db.salesOrders,
      )..where((o) => o.id.equals(orderId))).getSingleOrNull();
      if (order == null || order.status == 'cancelled') {
        throw const SalesValidationException(
          'Order is unavailable for cancellation.',
        );
      }
      final items = await orderItems(orderId);
      if (items.any((item) => item.deliveredQuantityMicros > 0)) {
        throw const SalesValidationException(
          'An order with delivered goods cannot be cancelled. Return delivered goods through the invoice return flow.',
        );
      }
      await (db.update(db.salesOrders)..where((o) => o.id.equals(orderId)))
          .write(const SalesOrdersCompanion(status: Value('cancelled')));
      // Any amount received with the order remains a customer advance liability.
      await _audit('sales_order', orderId, 'cancelled', reason.trim());
      await _saveIdempotency(
        idempotencyKey,
        'sales_order_cancellation',
        fingerprint,
        orderId,
      );
    });
  }

  Future<String> postDelivery(
    DeliveryDraft draft, {
    required String idempotencyKey,
    String? deviceSigningSecret,
  }) async {
    if (draft.quantitiesByOrderItem.isEmpty ||
        draft.cashReceivedPaisa < 0 ||
        draft.digitalReceivedPaisa < 0) {
      throw const SalesValidationException(
        'Add delivery quantities and valid payment.',
      );
    }
    final digitalMethod = (draft.digitalMethod ?? '').trim().toLowerCase();
    if (draft.digitalReceivedPaisa > 0 &&
        !const {'jazzcash', 'easypaisa', 'bank'}.contains(digitalMethod)) {
      throw const SalesValidationException(
        'Choose a valid digital payment method.',
      );
    }
    final receivedPaisa =
        draft.cashReceivedPaisa + draft.digitalReceivedPaisa;
    final fingerprint = jsonEncode({
      'order': draft.orderId,
      'quantities': draft.quantitiesByOrderItem,
      'cash': draft.cashReceivedPaisa,
      'digital': draft.digitalReceivedPaisa,
      'digitalMethod': digitalMethod,
      'person': draft.deliveryPerson,
      'dueDate': draft.dueDate?.toIso8601String(),
    });
    final deliveryId = _id('delivery');
    await db.transaction(() async {
      final previous = await _idempotent(
        idempotencyKey,
        'sales_delivery',
        fingerprint,
      );
      if (previous != null) return;
      final order = await (db.select(
        db.salesOrders,
      )..where((o) => o.id.equals(draft.orderId))).getSingleOrNull();
      if (order == null ||
          order.status == 'draft' ||
          order.status == 'cancelled' ||
          order.status == 'delivered') {
        throw const SalesValidationException(
          'Order is unavailable for delivery.',
        );
      }
      final customer = await _customer(order.customerId);
      final orderItems = await (db.select(
        db.salesOrderItems,
      )..where((i) => i.orderId.equals(order.id))).get();
      final selected = <({SalesOrderItem item, int qty})>[];
      for (final entry in draft.quantitiesByOrderItem.entries) {
        if (entry.value <= 0) {
          throw const SalesValidationException(
            'Delivered quantity must be positive.',
          );
        }
        final item = orderItems.where((i) => i.id == entry.key).firstOrNull;
        if (item == null ||
            item.deliveredQuantityMicros + entry.value > item.quantityMicros) {
          throw const SalesValidationException(
            'Delivery exceeds the ordered outstanding quantity.',
          );
        }
        selected.add((item: item, qty: entry.value));
      }
      if (selected.isEmpty) {
        throw const SalesValidationException('No valid delivery lines.');
      }

      final id = await _idempotent(
        idempotencyKey,
        'sales_delivery',
        fingerprint,
      );
      if (id != null) return;
      final deliveryAt = DateTime.now().toUtc();
      await db
          .into(db.salesDeliveries)
          .insert(
            SalesDeliveriesCompanion.insert(
              id: deliveryId,
              number: _number('DC'),
              orderId: order.id,
              customerId: customer.id,
              deliveryPerson: Value(_clean(draft.deliveryPerson)),
              notes: Value(_clean(draft.notes)),
              deliveredAt: deliveryAt,
            ),
          );
      var subtotal = 0;
      var totalDiscount = 0;
      var totalCost = 0;
      final invoiceId = _id('invoice');
      final simulatedStock = <String, ({int qty, int value, int wac})>{};
      final invoiceLines =
          <
            ({
              SalesOrderItem item,
              int qty,
              int baseQty,
              int gross,
              int discount,
              int cost,
              int stockQty,
              int stockValue,
              bool isService,
            })
          >[];
      for (final row in selected) {
        final item = row.item;
        final baseQty = _round(
          BigInt.from(row.qty) * BigInt.from(item.unitFactorMicros),
          BigInt.from(quantityScale),
        );
        final remaining = item.quantityMicros - item.deliveredQuantityMicros;
        final remainingDiscount =
            item.discountPaisa -
            _round(
              BigInt.from(item.discountPaisa) *
                  BigInt.from(item.deliveredQuantityMicros),
              BigInt.from(item.quantityMicros),
            );
        final discount = row.qty == remaining
            ? remainingDiscount
            : _round(
                BigInt.from(item.discountPaisa) * BigInt.from(row.qty),
                BigInt.from(item.quantityMicros),
              );
        final gross = _round(
          BigInt.from(row.qty) * BigInt.from(item.ratePaisa),
          BigInt.from(quantityScale),
        );
        if (discount > gross) {
          throw const SalesValidationException(
            'Order discount exceeds delivered value.',
          );
        }
        final product = await _product(item.productId);
        final isService = product.isService;
        final stock = isService
            ? (qty: 0, value: 0, wac: 0)
            : simulatedStock[item.productId] ?? await _stock(item.productId);
        if (!isService && stock.qty < baseQty) {
          throw const SalesValidationException(
            'Insufficient stock for this delivery.',
          );
        }
        final cost = isService
            ? 0
            : baseQty == stock.qty
            ? stock.value
            : _moneyFromWac(baseQty, stock.wac);
        final nextQty = stock.qty - baseQty;
        final nextValue = stock.value - cost;
        if (!isService) {
          simulatedStock[item.productId] = (
            qty: nextQty,
            value: nextValue,
            wac: nextQty == 0 ? 0 : _averageFrom(nextValue, nextQty),
          );
        }
        subtotal += gross;
        totalDiscount += discount;
        totalCost += cost;
        invoiceLines.add((
          item: item,
          qty: row.qty,
          baseQty: baseQty,
          gross: gross,
          discount: discount,
          cost: cost,
          stockQty: stock.qty,
          stockValue: stock.value,
          isService: isService,
        ));
      }
      final total = subtotal - totalDiscount;
      if (receivedPaisa > total) {
        throw const SalesValidationException(
          'Received payment cannot exceed the invoice total.',
        );
      }
      final advanceAvailable = await _customerAdvance(customer.id);
      final advanceApplied = advanceAvailable < total - receivedPaisa
          ? advanceAvailable
          : total - receivedPaisa;
      if (receivedPaisa + advanceApplied > total) {
        throw const SalesValidationException(
          'Received payment and advance exceed the invoice total.',
        );
      }
      final currentReceivable = await _customerReceivable(customer.id);
      final remainingReceivable =
          currentReceivable + total - receivedPaisa - advanceApplied;
      if (customer.creditLimitPaisa != null &&
          remainingReceivable > customer.creditLimitPaisa!) {
        throw const SalesValidationException(
          'Customer credit limit would be exceeded.',
        );
      }
      final invoiceNumber = _number('SI');
      await db
          .into(db.salesInvoices)
          .insert(
            SalesInvoicesCompanion.insert(
              id: invoiceId,
              number: invoiceNumber,
              deliveryId: deliveryId,
              orderId: order.id,
              customerId: customer.id,
              subtotalPaisa: subtotal,
              discountPaisa: totalDiscount,
              totalPaisa: total,
              cashReceivedPaisa: draft.cashReceivedPaisa,
              advanceAppliedPaisa: advanceApplied,
              invoicedAt: deliveryAt,
              dueDate: Value(
                total > receivedPaisa + advanceApplied ? draft.dueDate : null,
              ),
            ),
          );
      if (deviceSigningSecret != null && deviceSigningSecret.isNotEmpty) {
        final seal = computeTamperSeal(
          deviceSigningSecret: deviceSigningSecret,
          fields: {
            'id': invoiceId,
            'number': invoiceNumber,
            'customer_id': customer.id,
            'subtotal_paisa': subtotal,
            'discount_paisa': totalDiscount,
            'total_paisa': total,
            'cash_received_paisa': draft.cashReceivedPaisa,
            'advance_applied_paisa': advanceApplied,
            'invoiced_at_ms': deliveryAt.millisecondsSinceEpoch,
            'due_date_ms': draft.dueDate?.millisecondsSinceEpoch,
          },
        );
        await db.customStatement(
          'UPDATE sales_invoices SET tamper_seal = ? WHERE id = ?',
          [seal, invoiceId],
        );
      }
      for (final row in invoiceLines) {
        final invoiceItemId = _id('sii');
        await db
            .into(db.salesInvoiceItems)
            .insert(
              SalesInvoiceItemsCompanion.insert(
                id: invoiceItemId,
                invoiceId: invoiceId,
                orderItemId: row.item.id,
                productId: row.item.productId,
                unitName: row.item.unitName,
                unitFactorMicros: row.item.unitFactorMicros,
                quantityMicros: row.qty,
                baseQuantityMicros: row.baseQty,
                ratePaisa: row.item.ratePaisa,
                discountPaisa: row.discount,
                costSnapshotPaisa: row.cost,
                customTag: Value(row.item.customTag),
                customFieldsJson: Value(row.item.customFieldsJson),
                serialOrImei: Value(row.item.serialOrImei),
              ),
            );
        final remainingQty =
            row.item.quantityMicros -
            row.item.deliveredQuantityMicros -
            row.qty;
        await (db.update(
          db.salesOrderItems,
        )..where((i) => i.id.equals(row.item.id))).write(
          SalesOrderItemsCompanion(
            deliveredQuantityMicros: Value(
              row.item.deliveredQuantityMicros + row.qty,
            ),
          ),
        );
        if (!row.isService) {
          await db
              .into(db.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: _id('sm'),
                  productId: row.item.productId,
                  sourceType: 'sales_delivery',
                  sourceId: deliveryId,
                  sourceLineId: Value(invoiceItemId),
                  quantityDeltaMicros: -row.baseQty,
                  valueDeltaPaisa: -row.cost,
                  averageCostPaisaPerUnitMicros: row.baseQty == row.stockQty
                      ? 0
                      : _averageFrom(
                          row.stockValue - row.cost,
                          row.stockQty - row.baseQty,
                        ),
                  reason: const Value('Posted sales delivery'),
                  occurredAt: deliveryAt,
                ),
              );
        }
        if (remainingQty < 0) {
          throw const SalesValidationException('Invalid delivered quantity.');
        }
      }
      await _journal(_id('j'), 'sales_invoice', invoiceId, [
        _entry('accounts_receivable', debit: total),
        _entry('sales_revenue', credit: total),
        if (totalCost > 0) _entry('cost_of_goods_sold', debit: totalCost),
        if (totalCost > 0) _entry('inventory', credit: totalCost),
      ]);
      await _customerLedger(
        customer.id,
        'sales_invoice',
        invoiceId,
        receivable: total,
      );
      if (receivedPaisa > 0 || advanceApplied > 0) {
        await _journal(_id('j'), 'sales_settlement', invoiceId, [
          if (draft.cashReceivedPaisa > 0)
            _entry('cash', debit: draft.cashReceivedPaisa),
          if (draft.digitalReceivedPaisa > 0)
            _entry(
              'digital:$digitalMethod',
              debit: draft.digitalReceivedPaisa,
            ),
          if (advanceApplied > 0)
            _entry('customer_advances', debit: advanceApplied),
          _entry('accounts_receivable', credit: receivedPaisa + advanceApplied),
        ]);
        await _customerLedger(
          customer.id,
          'sales_settlement',
          invoiceId,
          receivable: -(receivedPaisa + advanceApplied),
          advance: -advanceApplied,
        );
      }
      final rows = await (db.select(
        db.salesOrderItems,
      )..where((i) => i.orderId.equals(order.id))).get();
      final done = rows.every(
        (i) => i.deliveredQuantityMicros == i.quantityMicros,
      );
      await (db.update(
        db.salesOrders,
      )..where((o) => o.id.equals(order.id))).write(
        SalesOrdersCompanion(
          status: Value(done ? 'delivered' : 'partially_delivered'),
        ),
      );
      await _audit('sales_delivery', deliveryId, 'posted', draft.notes);
      await _audit('sales_invoice', invoiceId, 'posted', 'Delivered goods');
      await _saveIdempotency(
        idempotencyKey,
        'sales_delivery',
        fingerprint,
        deliveryId,
      );
    });
    return await _resultIdempotency(idempotencyKey, deliveryId);
  }

  /// Frictionless 1-tap correction of a posted invoice inside an unlocked
  /// session. No repeated biometric/password prompt is shown; the edit is
  /// silently sealed with the device signing secret and the before/after
  /// snapshot is logged to the audit trail.
  Future<void> quickEditInvoice({
    required String invoiceId,
    required int cashReceivedPaisa,
    required String reason,
    required String deviceSigningSecret,
  }) async {
    if (cashReceivedPaisa < 0) {
      throw const SalesValidationException('Amount cannot be negative.');
    }
    final reasonText = reason.trim().isEmpty ? 'Quick edit' : reason.trim();
    await db.transaction(() async {
      final invoice = await (db.select(
        db.salesInvoices,
      )..where((row) => row.id.equals(invoiceId))).getSingleOrNull();
      if (invoice == null) {
        throw const SalesValidationException('Invoice not found.');
      }
      final before = {
        'id': invoice.id,
        'number': invoice.number,
        'customer_id': invoice.customerId,
        'subtotal_paisa': invoice.subtotalPaisa,
        'discount_paisa': invoice.discountPaisa,
        'total_paisa': invoice.totalPaisa,
        'cash_received_paisa': invoice.cashReceivedPaisa,
        'advance_applied_paisa': invoice.advanceAppliedPaisa,
        'invoiced_at_ms': invoice.invoicedAt.millisecondsSinceEpoch,
        'due_date_ms': invoice.dueDate?.millisecondsSinceEpoch,
      };
      await (db.update(
        db.salesInvoices,
      )..where((row) => row.id.equals(invoiceId))).write(
        SalesInvoicesCompanion(cashReceivedPaisa: Value(cashReceivedPaisa)),
      );
      final after = Map<String, dynamic>.from(before)
        ..['cash_received_paisa'] = cashReceivedPaisa;
      final seal = computeTamperSeal(
        deviceSigningSecret: deviceSigningSecret,
        fields: after.cast<String, dynamic>(),
      );
      await db.customStatement(
        'UPDATE sales_invoices SET tamper_seal = ? WHERE id = ?',
        [seal, invoiceId],
      );
      await _audit(
        'sales_invoice',
        invoiceId,
        'edited',
        reasonText,
        snapshot: jsonEncode({'before': before, 'after': after}),
      );
    });
  }

  Future<String> recordPayment({
    required String customerId,
    required int amountPaisa,
    required String idempotencyKey,
    String? reference,
  }) async {
    if (amountPaisa <= 0) {
      throw const SalesValidationException('Payment must be positive.');
    }
    final fingerprint = '$customerId:$amountPaisa:${_clean(reference)}';
    await db.transaction(() async {
      final old = await _idempotent(
        idempotencyKey,
        'customer_payment',
        fingerprint,
      );
      if (old != null) return;
      await _customer(customerId);
      final receivable = await _customerReceivable(customerId);
      final allocation = amountPaisa < receivable ? amountPaisa : receivable;
      final advance = amountPaisa - allocation;
      final id = _id('payment');
      await _journal(_id('j'), 'customer_payment', id, [
        _entry('cash', debit: amountPaisa),
        if (allocation > 0) _entry('accounts_receivable', credit: allocation),
        if (advance > 0) _entry('customer_advances', credit: advance),
      ]);
      await _customerLedger(
        customerId,
        'customer_payment',
        id,
        receivable: -allocation,
        advance: advance,
      );
      await _clearDueDatesIfSettled(customerId);
      await _audit('customer_payment', id, 'posted', reference);
      await _saveIdempotency(
        idempotencyKey,
        'customer_payment',
        fingerprint,
        id,
      );
    });
    return _resultIdempotency(idempotencyKey, '');
  }

  Future<String> reversePayment(
    String paymentId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw const SalesValidationException('A reversal reason is required.');
    }
    final fingerprint = '$paymentId:${reason.trim()}';
    await db.transaction(() async {
      if (await _idempotent(
            idempotencyKey,
            'sales_payment_reversal',
            fingerprint,
          ) !=
          null) {
        return;
      }
      final original =
          await (db.select(db.journalEntries)..where(
                (row) =>
                    row.sourceType.equals('customer_payment') &
                    row.sourceId.equals(paymentId),
              ))
              .getSingleOrNull();
      if (original == null) {
        throw const SalesValidationException('Customer payment not found.');
      }
      final existingReversal =
          await (db.select(db.journalEntries)..where(
                (row) =>
                    row.sourceType.equals('sales_payment_reversal') &
                    row.sourceId.equals(paymentId),
              ))
              .getSingleOrNull();
      if (existingReversal != null) {
        throw const SalesValidationException(
          'This payment was already reversed.',
        );
      }
      final ledger =
          await (db.select(db.customerLedgerEntries)..where(
                (row) =>
                    row.sourceType.equals('customer_payment') &
                    row.sourceId.equals(paymentId),
              ))
              .getSingleOrNull();
      if (ledger == null) {
        throw const SalesValidationException('Payment ledger entry not found.');
      }
      final lines = await (db.select(
        db.journalLines,
      )..where((line) => line.journalId.equals(original.id))).get();
      final reversalId = _id('payment-reversal');
      await _journal(
        _id('j'),
        'sales_payment_reversal',
        paymentId,
        [
          for (final line in lines)
            _entry(
              line.accountCode,
              debit: line.creditPaisa,
              credit: line.debitPaisa,
            ),
        ],
        reversalOf: original.id,
        reason: reason.trim(),
      );
      await _customerLedger(
        ledger.customerId,
        'sales_payment_reversal',
        paymentId,
        receivable: -ledger.receivableDeltaPaisa,
        advance: -ledger.advanceDeltaPaisa,
      );
      await _audit('customer_payment', paymentId, 'reversed', reason.trim());
      await _saveIdempotency(
        idempotencyKey,
        'sales_payment_reversal',
        fingerprint,
        reversalId,
      );
    });
    return _resultIdempotency(idempotencyKey, paymentId);
  }

  Future<void> reverseInvoice(
    String invoiceId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw const SalesValidationException('A reversal reason is required.');
    }
    final fingerprint = '$invoiceId:${reason.trim()}';
    await db.transaction(() async {
      if (await _idempotent(
            idempotencyKey,
            'sales_invoice_reversal',
            fingerprint,
          ) !=
          null) {
        return;
      }
      final invoice = await (db.select(
        db.salesInvoices,
      )..where((row) => row.id.equals(invoiceId))).getSingleOrNull();
      if (invoice == null) {
        throw const SalesValidationException('Invoice not found.');
      }
      final priorReversal =
          await (db.select(db.journalEntries)..where(
                (row) =>
                    row.sourceType.equals('sales_invoice_reversal') &
                    row.sourceId.equals(invoiceId),
              ))
              .getSingleOrNull();
      if (priorReversal != null) {
        throw const SalesValidationException(
          'This invoice was already reversed.',
        );
      }
      final returns = await (db.select(
        db.salesReturns,
      )..where((row) => row.invoiceId.equals(invoiceId))).get();
      if (returns.isNotEmpty) {
        throw const SalesValidationException(
          'An invoice with posted returns cannot be fully reversed.',
        );
      }

      final originalMovements =
          await (db.select(db.stockMovements)..where(
                (row) =>
                    row.sourceType.equals('sales_delivery') &
                    row.sourceId.equals(invoice.deliveryId),
              ))
              .get();
      final invoiceItems = await (db.select(
        db.salesInvoiceItems,
      )..where((row) => row.invoiceId.equals(invoiceId))).get();
      var hasInventoryItems = false;
      for (final item in invoiceItems) {
        if (!(await _product(item.productId)).isService) {
          hasInventoryItems = true;
          break;
        }
      }
      if (invoiceItems.isEmpty ||
          hasInventoryItems && originalMovements.isEmpty) {
        throw const SalesValidationException(
          'Invoice stock movements were not found.',
        );
      }
      for (final movement in originalMovements) {
        final later =
            await (db.select(db.stockMovements)..where(
                  (row) =>
                      row.productId.equals(movement.productId) &
                      row.sequence.isBiggerThanValue(movement.sequence),
                ))
                .get();
        if (later.any(
          (row) =>
              row.sourceType != 'sales_delivery' ||
              row.sourceId != invoice.deliveryId,
        )) {
          throw const SalesValidationException(
            'Cannot undo: later stock activity exists for an item in this invoice.',
          );
        }
      }

      final customerEntries = await (db.select(
        db.customerLedgerEntries,
      )..where((row) => row.customerId.equals(invoice.customerId))).get();
      final originalLedgerSequences = customerEntries
          .where(
            (row) =>
                (row.sourceType == 'sales_invoice' ||
                    row.sourceType == 'sales_settlement') &&
                row.sourceId == invoiceId,
          )
          .map((row) => row.sequence)
          .toSet();
      if (originalLedgerSequences.isEmpty) {
        throw const SalesValidationException(
          'Invoice ledger entries were not found.',
        );
      }
      final latestOriginalSequence = originalLedgerSequences.reduce(
        (a, b) => a > b ? a : b,
      );
      if (customerEntries.any(
        (row) =>
            row.sequence > latestOriginalSequence &&
            row.sourceType != 'sales_invoice_reversal',
      )) {
        throw const SalesValidationException(
          'Cannot undo: later customer account activity exists.',
        );
      }

      final originalJournals =
          await (db.select(db.journalEntries)..where(
                (row) =>
                    (row.sourceType.equals('sales_invoice') |
                        row.sourceType.equals('sales_settlement')) &
                    row.sourceId.equals(invoiceId),
              ))
              .get();
      if (!originalJournals.any((row) => row.sourceType == 'sales_invoice')) {
        throw const SalesValidationException('Invoice journal was not found.');
      }
      final now = DateTime.now().toUtc();
      for (final movement in originalMovements) {
        final stock = await _stock(movement.productId);
        final quantityDelta = -movement.quantityDeltaMicros;
        final valueDelta = -movement.valueDeltaPaisa;
        await db
            .into(db.stockMovements)
            .insert(
              StockMovementsCompanion.insert(
                id: _id('sm-reversal'),
                productId: movement.productId,
                sourceType: 'sales_invoice_reversal',
                sourceId: invoiceId,
                sourceLineId: Value(movement.sourceLineId),
                quantityDeltaMicros: quantityDelta,
                valueDeltaPaisa: valueDelta,
                averageCostPaisaPerUnitMicros: _averageFrom(
                  stock.value + valueDelta,
                  stock.qty + quantityDelta,
                ),
                reason: Value(reason.trim()),
                occurredAt: now,
              ),
            );
      }

      for (final item in invoiceItems) {
        final orderItem = await (db.select(
          db.salesOrderItems,
        )..where((row) => row.id.equals(item.orderItemId))).getSingle();
        final quantity =
            orderItem.deliveredQuantityMicros - item.quantityMicros;
        if (quantity < 0) {
          throw const SalesValidationException(
            'Cannot reverse: delivered quantity no longer matches this invoice.',
          );
        }
        await (db.update(
          db.salesOrderItems,
        )..where((row) => row.id.equals(orderItem.id))).write(
          SalesOrderItemsCompanion(deliveredQuantityMicros: Value(quantity)),
        );
      }

      for (final journal in originalJournals) {
        final lines = await (db.select(
          db.journalLines,
        )..where((row) => row.journalId.equals(journal.id))).get();
        await _journal(
          _id('j-reversal'),
          journal.sourceType == 'sales_invoice'
              ? 'sales_invoice_reversal'
              : 'sales_settlement_reversal',
          invoiceId,
          [
            for (final line in lines)
              _entry(
                line.accountCode,
                debit: line.creditPaisa,
                credit: line.debitPaisa,
              ),
          ],
          reversalOf: journal.id,
          reason: reason.trim(),
        );
      }

      final invoiceLedger = customerEntries.firstWhere(
        (row) => row.sourceType == 'sales_invoice' && row.sourceId == invoiceId,
      );
      final settlementLedger = customerEntries
          .where(
            (row) =>
                row.sourceType == 'sales_settlement' &&
                row.sourceId == invoiceId,
          )
          .firstOrNull;
      await _customerLedger(
        invoice.customerId,
        'sales_invoice_reversal',
        invoiceId,
        receivable:
            -invoiceLedger.receivableDeltaPaisa -
            (settlementLedger?.receivableDeltaPaisa ?? 0),
        advance: -(settlementLedger?.advanceDeltaPaisa ?? 0),
      );
      await (db.update(db.salesInvoices)
            ..where((row) => row.id.equals(invoiceId)))
          .write(const SalesInvoicesCompanion(dueDate: Value(null)));

      final remainingOrderItems = await (db.select(
        db.salesOrderItems,
      )..where((row) => row.orderId.equals(invoice.orderId))).get();
      final anyDelivered = remainingOrderItems.any(
        (row) => row.deliveredQuantityMicros > 0,
      );
      await (db.update(
        db.salesOrders,
      )..where((row) => row.id.equals(invoice.orderId))).write(
        SalesOrdersCompanion(
          status: Value(anyDelivered ? 'partially_delivered' : 'confirmed'),
        ),
      );
      await _clearDueDatesIfSettled(invoice.customerId);
      await _audit('sales_invoice', invoiceId, 'reversed', reason.trim());
      await _saveIdempotency(
        idempotencyKey,
        'sales_invoice_reversal',
        fingerprint,
        invoiceId,
      );
    });
  }

  Future<String> postReturn({
    required String invoiceId,
    required List<SalesReturnLineDraft> lines,
    required String reason,
    required bool goodsAccepted,
    required bool cashRefund,
    required String idempotencyKey,
  }) async {
    if (lines.isEmpty ||
        reason.trim().isEmpty ||
        lines.any((l) => l.quantityMicros <= 0)) {
      throw const SalesValidationException(
        'Return lines, positive quantities and reason are required.',
      );
    }
    final fingerprint = jsonEncode([
      invoiceId,
      reason.trim(),
      goodsAccepted,
      cashRefund,
      lines.map((l) => [l.invoiceItemId, l.quantityMicros]).toList(),
    ]);
    final returnId = _id('sr');
    await db.transaction(() async {
      final old = await _idempotent(
        idempotencyKey,
        'sales_return',
        fingerprint,
      );
      if (old != null) return;
      final invoice = await (db.select(
        db.salesInvoices,
      )..where((i) => i.id.equals(invoiceId))).getSingleOrNull();
      if (invoice == null) {
        throw const SalesValidationException('Original invoice was not found.');
      }
      var credit = 0;
      var cost = 0;
      final accepted =
          <({SalesInvoiceItem item, int qty, int base, int value, int cogs})>[];
      final returnedItemIds = <String>{};
      for (final line in lines) {
        if (!returnedItemIds.add(line.invoiceItemId)) {
          throw const SalesValidationException(
            'Combine duplicate invoice item return lines.',
          );
        }
        final item = await (db.select(
          db.salesInvoiceItems,
        )..where((i) => i.id.equals(line.invoiceItemId))).getSingleOrNull();
        if (item == null || item.invoiceId != invoiceId) {
          throw const SalesValidationException(
            'Return item must belong to the selected invoice.',
          );
        }
        final previous = await (db.select(
          db.salesReturnItems,
        )..where((r) => r.invoiceItemId.equals(item.id))).get();
        final returned = previous.fold<int>(0, (s, r) => s + r.quantityMicros);
        if (line.quantityMicros + returned > item.quantityMicros) {
          throw const SalesValidationException(
            'Return exceeds the invoiced quantity.',
          );
        }
        final netLine =
            _round(
              BigInt.from(item.quantityMicros) * BigInt.from(item.ratePaisa),
              BigInt.from(quantityScale),
            ) -
            item.discountPaisa;
        final value = line.quantityMicros + returned == item.quantityMicros
            ? netLine -
                  _round(
                    BigInt.from(netLine) * BigInt.from(returned),
                    BigInt.from(item.quantityMicros),
                  )
            : _round(
                BigInt.from(netLine) * BigInt.from(line.quantityMicros),
                BigInt.from(item.quantityMicros),
              );
        final base = _round(
          BigInt.from(line.quantityMicros) * BigInt.from(item.unitFactorMicros),
          BigInt.from(quantityScale),
        );
        final cogs = (await _product(item.productId)).isService
            ? 0
            : _round(
                BigInt.from(item.costSnapshotPaisa) *
                    BigInt.from(line.quantityMicros),
                BigInt.from(item.quantityMicros),
              );
        credit += value;
        cost += cogs;
        accepted.add((
          item: item,
          qty: line.quantityMicros,
          base: base,
          value: value,
          cogs: cogs,
        ));
      }
      if (credit <= 0) {
        throw const SalesValidationException('Return value must be positive.');
      }
      final receivable = await _customerReceivable(invoice.customerId);
      final creditToReceivable = cashRefund
          ? 0
          : (credit < receivable ? credit : receivable);
      final customerCredit = cashRefund ? 0 : credit - creditToReceivable;
      if (cashRefund) {
        final received = await _invoiceReceived(invoiceId);
        final returnedAlready = await _returnsCredit(
          invoiceId,
          cashRefund: true,
        );
        if (credit > received - returnedAlready) {
          throw const SalesValidationException(
            'Cash refund exceeds cash received on this invoice.',
          );
        }
      }
      await db
          .into(db.salesReturns)
          .insert(
            SalesReturnsCompanion.insert(
              id: returnId,
              number: _number('SR'),
              invoiceId: invoiceId,
              customerId: invoice.customerId,
              reason: reason.trim(),
              cashRefund: cashRefund,
              goodsAccepted: goodsAccepted,
              creditPaisa: credit,
              returnedAt: DateTime.now().toUtc(),
            ),
          );
      for (final row in accepted) {
        final id = _id('sri');
        await db
            .into(db.salesReturnItems)
            .insert(
              SalesReturnItemsCompanion.insert(
                id: id,
                returnId: returnId,
                invoiceItemId: row.item.id,
                productId: row.item.productId,
                quantityMicros: row.qty,
                baseQuantityMicros: row.base,
                creditPaisa: row.value,
                costSnapshotPaisa: row.cogs,
              ),
            );
        if (goodsAccepted && !(await _product(row.item.productId)).isService) {
          final stock = await _stock(row.item.productId);
          await db
              .into(db.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: _id('sm'),
                  productId: row.item.productId,
                  sourceType: 'sales_return',
                  sourceId: returnId,
                  sourceLineId: Value(id),
                  quantityDeltaMicros: row.base,
                  valueDeltaPaisa: row.cogs,
                  averageCostPaisaPerUnitMicros: stock.qty == 0
                      ? _averageFrom(row.cogs, row.base)
                      : _averageFrom(
                          stock.value + row.cogs,
                          stock.qty + row.base,
                        ),
                  reason: Value(reason.trim()),
                  occurredAt: DateTime.now().toUtc(),
                ),
              );
        }
      }
      final journal = <_Line>[
        _entry('sales_returns', debit: credit),
        if (cashRefund) _entry('cash', credit: credit),
        if (!cashRefund && creditToReceivable > 0)
          _entry('accounts_receivable', credit: creditToReceivable),
        if (customerCredit > 0)
          _entry('customer_advances', credit: customerCredit),
        if (goodsAccepted && cost > 0) _entry('inventory', debit: cost),
        if (goodsAccepted && cost > 0)
          _entry('cost_of_goods_sold', credit: cost),
      ];
      await _journal(_id('j'), 'sales_return', returnId, journal);
      await _customerLedger(
        invoice.customerId,
        'sales_return',
        returnId,
        receivable: -creditToReceivable,
        advance: customerCredit,
      );
      await _clearDueDatesIfSettled(invoice.customerId);
      await _audit('sales_return', returnId, 'posted', reason);
      await _saveIdempotency(
        idempotencyKey,
        'sales_return',
        fingerprint,
        returnId,
      );
    });
    return await _resultIdempotency(idempotencyKey, returnId);
  }

  Future<bool> verifyReconciliation() async {
    final movements = await db.select(db.stockMovements).get();
    final inventoryLines = await (db.select(
      db.journalLines,
    )..where((l) => l.accountCode.equals('inventory'))).get();
    if (movements.fold<int>(0, (s, m) => s + m.valueDeltaPaisa) !=
        inventoryLines.fold<int>(
          0,
          (s, l) => s + l.debitPaisa - l.creditPaisa,
        )) {
      return false;
    }
    final entries = await db.select(db.journalEntries).get();
    for (final entry in entries) {
      final lines = await (db.select(
        db.journalLines,
      )..where((l) => l.journalId.equals(entry.id))).get();
      if (lines.fold<int>(0, (s, l) => s + l.debitPaisa) !=
          lines.fold<int>(0, (s, l) => s + l.creditPaisa)) {
        return false;
      }
    }
    final ledger = await db.select(db.customerLedgerEntries).get();
    final ar = await (db.select(
      db.journalLines,
    )..where((l) => l.accountCode.equals('accounts_receivable'))).get();
    final advances = await (db.select(
      db.journalLines,
    )..where((l) => l.accountCode.equals('customer_advances'))).get();
    final jAr = ar.fold<int>(0, (s, l) => s + l.debitPaisa - l.creditPaisa);
    final jAdvance = advances.fold<int>(
      0,
      (s, l) => s + l.creditPaisa - l.debitPaisa,
    );
    return jAr == ledger.fold<int>(0, (s, e) => s + e.receivableDeltaPaisa) &&
        jAdvance == ledger.fold<int>(0, (s, e) => s + e.advanceDeltaPaisa);
  }

  Future<String?> _idempotent(
    String key,
    String operation,
    String fingerprint,
  ) async {
    if (key.trim().isEmpty) {
      throw const SalesValidationException('Idempotency key is required.');
    }
    final previous = await (db.select(
      db.idempotencyRecords,
    )..where((r) => r.key.equals(key))).getSingleOrNull();
    if (previous == null) return null;
    if (previous.operation != operation ||
        previous.fingerprint != fingerprint) {
      throw const SalesValidationException('Idempotency key conflict.');
    }
    return previous.resultId;
  }

  Future<void> _saveIdempotency(
    String key,
    String operation,
    String fingerprint,
    String id,
  ) => db
      .into(db.idempotencyRecords)
      .insert(
        IdempotencyRecordsCompanion.insert(
          key: key,
          operation: operation,
          fingerprint: fingerprint,
          resultId: id,
          occurredAt: DateTime.now().toUtc(),
        ),
      );
  Future<String> _resultIdempotency(String key, String fallback) async =>
      (await (db.select(
        db.idempotencyRecords,
      )..where((r) => r.key.equals(key))).getSingleOrNull())?.resultId ??
      fallback;

  Future<Customer> _customer(String id) async =>
      await (db.select(
        db.customers,
      )..where((c) => c.id.equals(id))).getSingleOrNull() ??
      (throw const SalesValidationException('Choose an existing customer.'));
  Future<Product> _product(String id) async =>
      await (db.select(
        db.products,
      )..where((p) => p.id.equals(id))).getSingleOrNull() ??
      (throw const SalesValidationException('Choose an existing product.'));

  Map<String, String> _customFields(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic>) {
        return {
          for (final entry in decoded.entries)
            if (entry.value is String) entry.key: entry.value as String,
        };
      }
    } on FormatException {
      return const {};
    }
    return const {};
  }

  Future<int> _customerReceivable(String id) async =>
      (await (db.select(
        db.customerLedgerEntries,
      )..where((e) => e.customerId.equals(id))).get()).fold<int>(
        0,
        (s, e) => s + e.receivableDeltaPaisa,
      );

  Future<void> _clearDueDatesIfSettled(String customerId) async {
    if (await _customerReceivable(customerId) > 0) return;
    await (db.update(db.salesInvoices)
          ..where((invoice) => invoice.customerId.equals(customerId)))
        .write(const SalesInvoicesCompanion(dueDate: Value(null)));
  }

  Future<int> _customerAdvance(String id) async =>
      (await (db.select(
        db.customerLedgerEntries,
      )..where((e) => e.customerId.equals(id))).get()).fold<int>(
        0,
        (s, e) => s + e.advanceDeltaPaisa,
      );
  Future<int> _invoiceReceived(String id) async {
    final invoice = await (db.select(
      db.salesInvoices,
    )..where((i) => i.id.equals(id))).getSingle();
    final settle =
        await (db.select(db.journalEntries)..where(
              (j) =>
                  j.sourceType.equals('sales_settlement') &
                  j.sourceId.equals(id),
            ))
            .getSingleOrNull();
    if (settle == null) return invoice.cashReceivedPaisa;
    final lines =
        await (db.select(db.journalLines)..where(
              (l) =>
                  l.journalId.equals(settle.id) & l.accountCode.equals('cash'),
            ))
            .get();
    return lines.fold<int>(0, (s, l) => s + l.debitPaisa);
  }

  Future<int> _returnsCredit(
    String invoiceId, {
    required bool cashRefund,
  }) async {
    final returns =
        await (db.select(db.salesReturns)..where(
              (r) =>
                  r.invoiceId.equals(invoiceId) &
                  r.cashRefund.equals(cashRefund),
            ))
            .get();
    return returns.fold<int>(0, (s, r) => s + r.creditPaisa);
  }

  Future<({int qty, int value, int wac})> _stock(String productId) async {
    final rows = await (db.select(
      db.stockMovements,
    )..where((m) => m.productId.equals(productId))).get();
    final qty = rows.fold<int>(0, (s, m) => s + m.quantityDeltaMicros);
    final value = rows.fold<int>(0, (s, m) => s + m.valueDeltaPaisa);
    final wac = qty == 0 ? 0 : _averageFrom(value, qty);
    return (qty: qty, value: value, wac: wac);
  }

  int _moneyFromWac(int qtyMicros, int wac) => _round(
    BigInt.from(qtyMicros) * BigInt.from(wac),
    BigInt.from(_moneyScale),
  );
  int _averageFrom(int valuePaisa, int qtyMicros) => qtyMicros == 0
      ? 0
      : _round(
          BigInt.from(valuePaisa) * BigInt.from(_moneyScale),
          BigInt.from(qtyMicros),
        );
  Future<void> _customerLedger(
    String customerId,
    String source,
    String sourceId, {
    int receivable = 0,
    int advance = 0,
  }) => db
      .into(db.customerLedgerEntries)
      .insert(
        CustomerLedgerEntriesCompanion.insert(
          id: _id('cl'),
          customerId: customerId,
          sourceType: source,
          sourceId: sourceId,
          receivableDeltaPaisa: Value(receivable),
          advanceDeltaPaisa: Value(advance),
          occurredAt: DateTime.now().toUtc(),
        ),
      );
  Future<void> _journal(
    String id,
    String source,
    String sourceId,
    List<_Line> lines, {
    String? reversalOf,
    String? reason,
  }) async {
    final debit = lines.fold<int>(0, (s, l) => s + l.debit);
    final credit = lines.fold<int>(0, (s, l) => s + l.credit);
    if (lines.length < 2 ||
        debit != credit ||
        lines.any(
          (l) => l.debit < 0 || l.credit < 0 || (l.debit > 0 && l.credit > 0),
        )) {
      throw const SalesValidationException('Journal is not balanced.');
    }
    await db
        .into(db.journalEntries)
        .insert(
          JournalEntriesCompanion.insert(
            id: id,
            sourceType: source,
            sourceId: sourceId,
            reversalOfId: Value(reversalOf),
            reason: Value(_clean(reason)),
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
    String? reason, {
    String? snapshot,
  }) async => db
      .into(db.auditEvents)
      .insert(
        AuditEventsCompanion.insert(
          id: _id('audit'),
          entityType: type,
          entityId: id,
          action: action,
          reason: Value(_clean(reason)),
          snapshotJson: Value(snapshot),
          occurredAt: DateTime.now().toUtc(),
        ),
      );
  void _validateLines(List<SalesLineDraft> lines) {
    if (lines.isEmpty) {
      throw const SalesValidationException('Add at least one product.');
    }
    final keys = <String>{};
    for (final l in lines) {
      if (l.productId.isEmpty ||
          l.unitName.trim().isEmpty ||
          l.unitFactorMicros <= 0 ||
          l.quantityMicros <= 0 ||
          (l.ratePaisa != null && l.ratePaisa! < 0) ||
          l.discountPaisa < 0 ||
          (l.customTag?.trim().length ?? 0) > 100 ||
          l.customFields.length > 2 ||
          l.customFields.entries.any(
            (entry) =>
                entry.key.trim().isEmpty ||
                entry.key.trim().length > 80 ||
                entry.value.length > 500,
          )) {
        throw const SalesValidationException(
          'Check product, unit, quantity, rate, discount and custom item details.',
        );
      }
      if (!keys.add('${l.productId}:${l.unitName.toLowerCase()}')) {
        throw const SalesValidationException(
          'Combine duplicate product/unit lines.',
        );
      }
    }
  }
}

class _Line {
  const _Line(this.account, this.debit, this.credit);
  final String account;
  final int debit;
  final int credit;
}

_Line _entry(String account, {int debit = 0, int credit = 0}) =>
    _Line(account, debit, credit);
int _round(BigInt n, BigInt d) => ((n + d ~/ BigInt.two) ~/ d).toInt();
List<int> _allocate(List<int> weights, int amount) {
  if (weights.isEmpty) return const [];
  var total = weights.fold<int>(0, (a, b) => a + b);
  final actual = total == 0 ? List<int>.filled(weights.length, 1) : weights;
  if (total == 0) total = weights.length;
  final result = actual
      .map(
        (w) => (BigInt.from(amount) * BigInt.from(w) ~/ BigInt.from(total))
            .toInt(),
      )
      .toList();
  var remainder = amount - result.fold<int>(0, (a, b) => a + b);
  for (var i = 0; remainder > 0; i = (i + 1) % result.length) {
    result[i]++;
    remainder--;
  }
  return result;
}

String? _clean(String? value) {
  final v = value?.trim();
  return v == null || v.isEmpty ? null : v;
}

String _number(String prefix) =>
    '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
String _id(String prefix) =>
    '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
int _counter = 0;
