import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/purchases/purchase_repository.dart';
import 'package:saeed_traders/features/suppliers/supplier_repository.dart';

void main() {
  late LocalDatabase db;
  late PurchaseRepository purchases;

  setUp(() async {
    db = LocalDatabase(NativeDatabase.memory());
    purchases = PurchaseRepository(db);
    await SupplierRepository(db).save(
      const SupplierDraft(
        name: 'North Supplier',
        contactName: 'Ali',
        phone: '03001234567',
        address: 'Warehouse',
        market: 'Akbari',
        notes: 'Test record',
        isActive: true,
      ),
    );
    await db
        .into(db.products)
        .insert(
          ProductsCompanion.insert(
            id: 'flour',
            name: 'Flour',
            sku: 'FL-01',
            category: const Value('Food'),
            purchasePricePaisa: 10000,
            sellingPricePaisa: 12000,
            baseUnit: 'Bag',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
  });
  tearDown(() => db.close());

  Future<String> supplier() async =>
      (await db.select(db.suppliers).getSingle()).id;
  PurchaseLineDraft line({int qty = 5000000, int rate = 10000}) =>
      PurchaseLineDraft(
        productId: 'flour',
        unitName: 'Bag',
        unitFactorMicros: quantityScale,
        quantityMicros: qty,
        ratePaisa: rate,
      );

  test('receipt due dates are stored only for unpaid balances', () async {
    final supplierId = await supplier();
    final dueDate = DateTime(2026, 12, 20);
    await purchases.postReceipt(
      PurchaseReceiptDraft(
        supplierId: supplierId,
        invoiceNumber: 'DATED-RECEIPT',
        lines: [line()],
        freightPaisa: 0,
        cashPaidPaisa: 10000,
        dueDate: dueDate,
      ),
      idempotencyKey: 'dated-receipt',
    );
    final receipt = (await db.select(db.purchaseReceipts).getSingle());
    expect(receipt.dueDate?.toLocal(), dueDate);

    await purchases.postReceipt(
      PurchaseReceiptDraft(
        supplierId: supplierId,
        invoiceNumber: 'PAID-RECEIPT',
        lines: [line()],
        freightPaisa: 0,
        cashPaidPaisa: 50000,
        dueDate: dueDate,
      ),
      idempotencyKey: 'paid-receipt',
    );
    final receipts = await db.select(db.purchaseReceipts).get();
    expect(receipts.last.dueDate, null);
    await purchases.recordSupplierPayment(
      supplierId,
      40000,
      idempotencyKey: 'settle-dated-receipt',
    );
    expect(
      (await db.select(db.purchaseReceipts).get()).every(
        (row) => row.dueDate == null,
      ),
      isTrue,
    );
  });

  test(
    'purchase receipt, cost and journals persist after reopening file SQLite',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-purchase-persist-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}purchase.sqlite',
      );
      final persisted = LocalDatabase(NativeDatabase(file));
      String receiptId = '';
      try {
        await SupplierRepository(persisted).save(
          const SupplierDraft(
            name: 'Persisted Supplier',
            contactName: null,
            phone: null,
            address: null,
            market: null,
            notes: null,
            isActive: true,
          ),
        );
        final persistedSupplier = await persisted
            .select(persisted.suppliers)
            .getSingle();
        await persisted
            .into(persisted.products)
            .insert(
              ProductsCompanion.insert(
                id: 'persistent-rice',
                name: 'Rice',
                sku: 'R-01',
                purchasePricePaisa: 10000,
                sellingPricePaisa: 12000,
                baseUnit: 'Bag',
                createdAt: DateTime.utc(2026, 12, 1),
                updatedAt: DateTime.utc(2026, 12, 1),
              ),
            );
        receiptId = await PurchaseRepository(persisted).postReceipt(
          PurchaseReceiptDraft(
            supplierId: persistedSupplier.id,
            invoiceNumber: 'PERSIST-1',
            lines: [
              PurchaseLineDraft(
                productId: 'persistent-rice',
                unitName: 'Bag',
                unitFactorMicros: quantityScale,
                quantityMicros: 2000000,
                ratePaisa: 45678,
              ),
            ],
            freightPaisa: 123,
            cashPaidPaisa: 0,
          ),
          idempotencyKey: 'persistent-receipt',
        );
        await persisted.close();
        final reopened = LocalDatabase(NativeDatabase(file));
        try {
          expect(
            (await reopened.select(reopened.purchaseReceipts).getSingle()).id,
            receiptId,
          );
          expect(
            (await reopened.select(reopened.purchaseReceiptItems).getSingle())
                .capitalizedCostPaisa,
            91479,
          );
          expect(
            (await reopened.select(reopened.stockMovements).getSingle())
                .quantityDeltaMicros,
            2000000,
          );
          expect(
            await PurchaseRepository(reopened).verifyReconciliation(),
            isTrue,
          );
        } finally {
          await reopened.close();
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'PO does not increase stock; partial receipts post actual stock and payable',
    () async {
      final supplierId = await supplier();
      final poId = await purchases.createOrder(
        PurchaseOrderDraft(
          supplierId: supplierId,
          lines: [line(qty: 10000000)],
        ),
      );
      expect((await db.select(db.stockMovements).get()), isEmpty);
      expect((await db.select(db.purchaseOrders).getSingle()).status, 'open');
      final firstId = await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: supplierId,
          invoiceNumber: 'INV-1',
          orderId: poId,
          lines: [line(qty: 5000000)],
          freightPaisa: 100,
          cashPaidPaisa: 20000,
        ),
        idempotencyKey: 'receipt-one',
      );
      expect(
        (await db.select(db.stockMovements).get()).single.quantityDeltaMicros,
        5000000,
      );
      expect(
        (await db.select(db.purchaseReceipts).getSingle()).validationState,
        'pending_server_validation',
      );
      expect(
        (await db.select(db.supplierLedgerEntries).get())
            .single
            .payableDeltaPaisa,
        30100,
      );
      expect(
        (await db.select(db.purchaseOrders).getSingle()).status,
        'partially_received',
      );
      expect(await purchases.verifyReconciliation(), isTrue);
      await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: supplierId,
          invoiceNumber: 'INV-2',
          orderId: poId,
          lines: [line(qty: 5000000, rate: 20000)],
          freightPaisa: 0,
          cashPaidPaisa: 0,
        ),
        idempotencyKey: 'receipt-two',
      );
      expect(
        (await db.select(db.purchaseOrders).getSingle()).status,
        'received',
      );
      final rows = await (db.select(
        db.stockMovements,
      )..where((m) => m.productId.equals('flour'))).get();
      expect(
        rows.fold<int>(0, (a, row) => a + row.quantityDeltaMicros),
        10000000,
      );
      expect(rows.last.averageCostPaisaPerUnitMicros, 15010000000);
      expect(await purchases.verifyReconciliation(), isTrue);
      expect(firstId, isNotEmpty);
    },
  );

  test(
    'receipt retry is idempotent and key reuse with changed data is rejected',
    () async {
      final id = await supplier();
      final draft = PurchaseReceiptDraft(
        supplierId: id,
        invoiceNumber: 'IDEM-1',
        lines: [line()],
        freightPaisa: 0,
        cashPaidPaisa: 0,
      );
      final first = await purchases.postReceipt(
        draft,
        idempotencyKey: 'same-key',
      );
      final retry = await purchases.postReceipt(
        draft,
        idempotencyKey: 'same-key',
      );
      expect(retry, first);
      expect(await db.select(db.purchaseReceipts).get(), hasLength(1));
      expect(await db.select(db.journalEntries).get(), hasLength(1));
      await expectLater(
        purchases.postReceipt(
          PurchaseReceiptDraft(
            supplierId: id,
            invoiceNumber: 'OTHER',
            lines: [line()],
            freightPaisa: 0,
            cashPaidPaisa: 0,
          ),
          idempotencyKey: 'same-key',
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
    },
  );

  test(
    'supplier advances remain separate and are applied as a separate journal credit',
    () async {
      final id = await supplier();
      await purchases.recordSupplierAdvance(
        id,
        5000,
        idempotencyKey: 'advance-1',
      );
      await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: id,
          invoiceNumber: 'ADV-1',
          lines: [line()],
          freightPaisa: 0,
          cashPaidPaisa: 1000,
          advancesAppliedPaisa: 2000,
        ),
        idempotencyKey: 'advance-receipt',
      );
      final ledger = await db.select(db.supplierLedgerEntries).get();
      expect(ledger.fold<int>(0, (a, e) => a + e.advanceDeltaPaisa), 3000);
      expect(ledger.fold<int>(0, (a, e) => a + e.payableDeltaPaisa), 47000);
      expect(await purchases.verifyReconciliation(), isTrue);
    },
  );

  test(
    'invalid negative stock adjustments are rejected without writes',
    () async {
      await expectLater(
        purchases.adjustStock(
          productId: 'flour',
          quantityDeltaMicros: -1,
          reason: 'Count correction',
          idempotencyKey: 'negative',
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
      expect(await db.select(db.stockAdjustments).get(), isEmpty);
    },
  );

  test(
    'opening stock reconciliation requires and preserves an exact unit cost',
    () async {
      await expectLater(
        purchases.adjustStock(
          productId: 'flour',
          quantityDeltaMicros: quantityScale,
          reason: 'Found stock',
          idempotencyKey: 'found-no-cost',
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
      await purchases.adjustStock(
        productId: 'flour',
        quantityDeltaMicros: quantityScale,
        unitCostPaisa: 12345,
        reason: 'Opening count',
        idempotencyKey: 'found-with-cost',
      );
      final movement = (await db.select(db.stockMovements).get()).single;
      expect(movement.valueDeltaPaisa, 12345);
      expect(movement.averageCostPaisaPerUnitMicros, 12345000000);
      expect(await purchases.verifyReconciliation(), isTrue);
    },
  );

  test(
    'supplier payment reduces payable but cannot be silently treated as advance',
    () async {
      final id = await supplier();
      await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: id,
          invoiceNumber: 'PAY-1',
          lines: [line()],
          freightPaisa: 0,
          cashPaidPaisa: 0,
        ),
        idempotencyKey: 'pay-receipt',
      );
      await purchases.recordSupplierPayment(id, 10000, idempotencyKey: 'pay-1');
      final ledger = await db.select(db.supplierLedgerEntries).get();
      expect(
        ledger.fold<int>(0, (sum, entry) => sum + entry.payableDeltaPaisa),
        40000,
      );
      expect(
        ledger.fold<int>(0, (sum, entry) => sum + entry.advanceDeltaPaisa),
        0,
      );
      await expectLater(
        purchases.recordSupplierPayment(
          id,
          50000,
          idempotencyKey: 'pay-too-much',
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
      expect(await purchases.verifyReconciliation(), isTrue);
    },
  );

  test(
    'supplier payment undo reverses its journal and ledger entries',
    () async {
      final supplierId = await supplier();
      await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: supplierId,
          invoiceNumber: 'UNDO-PAYMENT-RECEIPT',
          lines: [line()],
          freightPaisa: 0,
          cashPaidPaisa: 0,
        ),
        idempotencyKey: 'undo-payment-receipt',
      );
      final paymentId = await purchases.recordSupplierPayment(
        supplierId,
        10000,
        idempotencyKey: 'undo-payment',
      );

      await purchases.reverseSupplierPayment(
        paymentId,
        reason: 'Immediate undo',
        idempotencyKey: 'undo-payment-reversal',
      );

      final ledger = await (db.select(
        db.supplierLedgerEntries,
      )..where((entry) => entry.supplierId.equals(supplierId))).get();
      expect(
        ledger.fold<int>(0, (sum, entry) => sum + entry.payableDeltaPaisa),
        50000,
      );
      expect(await purchases.verifyReconciliation(), isTrue);
    },
  );

  test(
    'purchase returns, damaged stock and physical count keep journals reconciled',
    () async {
      final id = await supplier();
      final receiptId = await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: id,
          invoiceNumber: 'RETURN-1',
          lines: [line(qty: 10000000)],
          freightPaisa: 0,
          cashPaidPaisa: 0,
        ),
        idempotencyKey: 'return-receipt',
      );
      await purchases.postPurchaseReturn(
        receiptId: receiptId,
        lines: [(productId: 'flour', quantityMicros: 2000000)],
        reason: 'Damaged bags returned to supplier',
        idempotencyKey: 'return-1',
      );
      await purchases.adjustStock(
        productId: 'flour',
        quantityDeltaMicros: -1000000,
        reason: 'Wet stock written off',
        damaged: true,
        idempotencyKey: 'damage-1',
      );
      await purchases.adjustStock(
        productId: 'flour',
        quantityDeltaMicros: -2000000,
        reason: 'Physical count discrepancy',
        idempotencyKey: 'count-1',
      );
      final quantity =
          (await (db.select(
            db.stockMovements,
          )..where((m) => m.productId.equals('flour'))).get()).fold<int>(
            0,
            (a, row) => a + row.quantityDeltaMicros,
          );
      expect(quantity, 5000000);
      expect(await purchases.verifyReconciliation(), isTrue);
      await expectLater(
        purchases.postPurchaseReturn(
          receiptId: receiptId,
          lines: [(productId: 'flour', quantityMicros: 9000000)],
          reason: 'too many',
          idempotencyKey: 'return-excess',
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
    },
  );

  test('reversal records a balanced offset and restores stock', () async {
    final id = await supplier();
    final receipt = await purchases.postReceipt(
      PurchaseReceiptDraft(
        supplierId: id,
        invoiceNumber: 'REV-1',
        lines: [line()],
        freightPaisa: 0,
        cashPaidPaisa: 0,
      ),
      idempotencyKey: 'rev-receipt',
    );
    await purchases.reverseReceipt(
      receipt,
      reason: 'Invoice entered in error',
      idempotencyKey: 'rev-1',
    );
    expect(
      (await (db.select(
        db.stockMovements,
      )..where((m) => m.productId.equals('flour'))).get()).fold<int>(
        0,
        (a, m) => a + m.quantityDeltaMicros,
      ),
      0,
    );
    expect(await purchases.verifyReconciliation(), isTrue);
  });

  test(
    'cash purchase returns can be refunded without changing supplier payable',
    () async {
      final id = await supplier();
      final receipt = await purchases.postReceipt(
        PurchaseReceiptDraft(
          supplierId: id,
          invoiceNumber: 'CASH-1',
          lines: [line()],
          freightPaisa: 0,
          cashPaidPaisa: 50000,
        ),
        idempotencyKey: 'cash-purchase',
      );
      await purchases.postPurchaseReturn(
        receiptId: receipt,
        lines: [(productId: 'flour', quantityMicros: 1000000)],
        reason: 'Supplier refunded cash for a damaged bag',
        idempotencyKey: 'cash-return',
        cashRefund: true,
      );
      final ledger = await db.select(db.supplierLedgerEntries).get();
      expect(
        ledger.fold<int>(0, (sum, entry) => sum + entry.payableDeltaPaisa),
        0,
      );
      expect(
        (await db.select(db.purchaseReturns).getSingle()).cashRefund,
        isTrue,
      );
      expect(await purchases.verifyReconciliation(), isTrue);
    },
  );

  test(
    'failed journal insert rolls back receipt, movement, supplier ledger and key',
    () async {
      final id = await supplier();
      await db.customStatement(
        "CREATE TRIGGER fail_purchase_journal BEFORE INSERT ON journal_lines WHEN NEW.account_code = 'supplier_payables' BEGIN SELECT RAISE(ABORT, 'injected journal failure'); END",
      );
      await expectLater(
        purchases.postReceipt(
          PurchaseReceiptDraft(
            supplierId: id,
            invoiceNumber: 'ROLL-1',
            lines: [line()],
            freightPaisa: 0,
            cashPaidPaisa: 0,
          ),
          idempotencyKey: 'rollback',
        ),
        throwsA(anything),
      );
      expect(await db.select(db.purchaseReceipts).get(), isEmpty);
      expect(await db.select(db.purchaseReceiptItems).get(), isEmpty);
      expect(await db.select(db.stockMovements).get(), isEmpty);
      expect(await db.select(db.supplierLedgerEntries).get(), isEmpty);
      expect(await db.select(db.idempotencyRecords).get(), isEmpty);
    },
  );
}
