import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/customers/customer_repository.dart';
import 'package:saeed_traders/features/purchases/purchase_repository.dart';
import 'package:saeed_traders/features/sales/sales_repository.dart';
import 'package:saeed_traders/features/suppliers/supplier_repository.dart';

void main() {
  late LocalDatabase db;
  late SalesRepository sales;
  late String customerId;

  setUp(() async {
    db = LocalDatabase(NativeDatabase.memory());
    sales = SalesRepository(db);
    await CustomerRepository(db).save(
      const CustomerDraft(
        shopName: 'City Store',
        contactName: 'Sara',
        phone: '03000000001',
        address: 'Main road',
        market: 'Central',
        creditLimitPaisa: null,
        notes: null,
        isActive: true,
      ),
    );
    customerId = (await db.select(db.customers).getSingle()).id;
    await db
        .into(db.products)
        .insert(
          ProductsCompanion.insert(
            id: 'rice',
            name: 'Rice',
            sku: 'RICE-1',
            category: const Value('Food'),
            purchasePricePaisa: 9000,
            sellingPricePaisa: 12000,
            minimumSellingPricePaisa: const Value(10000),
            baseUnit: 'Bag',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
    await db
        .into(db.productUnits)
        .insert(
          ProductUnitsCompanion.insert(
            id: 'rice-carton',
            productId: 'rice',
            name: 'Carton',
            baseUnitsMicros: 2000000,
          ),
        );
    await SupplierRepository(db).save(
      const SupplierDraft(
        name: 'Rice supplier',
        contactName: null,
        phone: null,
        address: null,
        market: null,
        notes: null,
        isActive: true,
      ),
    );
    final supplier = (await db.select(db.suppliers).getSingle()).id;
    await PurchaseRepository(db).postReceipt(
      PurchaseReceiptDraft(
        supplierId: supplier,
        invoiceNumber: 'RICE-OPEN',
        freightPaisa: 0,
        cashPaidPaisa: 0,
        lines: const [
          PurchaseLineDraft(
            productId: 'rice',
            unitName: 'Bag',
            unitFactorMicros: quantityScale,
            quantityMicros: 10000000,
            ratePaisa: 10000,
          ),
        ],
      ),
      idempotencyKey: 'seed-stock',
    );
  });

  tearDown(() => db.close());

  SalesLineDraft line({
    int qty = 3000000,
    String unit = 'Bag',
    int factor = quantityScale,
  }) => SalesLineDraft(
    productId: 'rice',
    unitName: unit,
    unitFactorMicros: factor,
    quantityMicros: qty,
  );

  test(
    'service sales post without stock and preserve custom line details through reversal',
    () async {
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: 'repair-session',
              name: 'Repair service',
              sku: 'SVC-REPAIR',
              purchasePricePaisa: 0,
              sellingPricePaisa: 25000,
              baseUnit: 'Session',
              isService: const Value(true),
              customTag: const Value('Service'),
              customFieldsJson: const Value('{"IMEI / Serial":"SN-12345"}'),
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          );
      final supplierId = (await db.select(db.suppliers).getSingle()).id;
      await expectLater(
        PurchaseRepository(db).adjustStock(
          productId: 'repair-session',
          quantityDeltaMicros: quantityScale,
          reason: 'Unexpected stock',
          idempotencyKey: 'service-stock-adjustment',
          unitCostPaisa: 0,
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
      await expectLater(
        PurchaseRepository(db).postReceipt(
          PurchaseReceiptDraft(
            supplierId: supplierId,
            invoiceNumber: 'SERVICE-RECEIPT',
            freightPaisa: 0,
            cashPaidPaisa: 0,
            lines: const [
              PurchaseLineDraft(
                productId: 'repair-session',
                unitName: 'Session',
                unitFactorMicros: quantityScale,
                quantityMicros: quantityScale,
                ratePaisa: 25000,
              ),
            ],
          ),
          idempotencyKey: 'service-purchase-receipt',
        ),
        throwsA(isA<PurchaseValidationException>()),
      );
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: const [
            SalesLineDraft(
              productId: 'repair-session',
              unitName: 'Session',
              unitFactorMicros: quantityScale,
              quantityMicros: quantityScale,
              ratePaisa: 25000,
              customTag: 'Warranty',
              customFields: {'IMEI / Serial': 'SN-12345'},
            ),
          ],
        ),
        idempotencyKey: 'service-order',
      );
      final item = (await sales.orderItems(order)).single;
      final delivery = await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: quantityScale},
          cashReceivedPaisa: 25000,
        ),
        idempotencyKey: 'service-delivery',
      );
      final invoice = (await db.select(db.salesInvoices).getSingle());
      final invoiceItem = (await sales.invoiceItems(invoice.id)).single;

      expect(delivery, isNotEmpty);
      expect(invoice.totalPaisa, 25000);
      expect(invoice.cashReceivedPaisa, 25000);
      expect(invoiceItem.customTag, 'Warranty');
      expect(jsonDecode(invoiceItem.customFieldsJson), {
        'IMEI / Serial': 'SN-12345',
      });
      expect(
        (await db.select(db.stockMovements).get()).where(
          (movement) => movement.productId == 'repair-session',
        ),
        isEmpty,
      );
      final invoiceJournal = (await db.select(db.journalEntries).get())
          .singleWhere((entry) => entry.sourceType == 'sales_invoice');
      final invoiceAccounts =
          (await (db.select(
                db.journalLines,
              )..where((row) => row.journalId.equals(invoiceJournal.id))).get())
              .map((row) => row.accountCode)
              .toSet();
      expect(
        invoiceAccounts,
        containsAll({'accounts_receivable', 'sales_revenue'}),
      );
      expect(
        invoiceAccounts,
        isNot(contains(anyOf('inventory', 'cost_of_goods_sold'))),
      );
      expect(await sales.verifyReconciliation(), isTrue);

      await sales.reverseInvoice(
        invoice.id,
        reason: 'Undo service invoice',
        idempotencyKey: 'service-invoice-reversal',
      );

      expect(
        (await db.select(db.stockMovements).get()).where(
          (movement) => movement.productId == 'repair-session',
        ),
        isEmpty,
      );
      expect(await sales.outstandingFor(customerId), 0);
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'orders and advances do not affect stock or revenue; advances stay separate',
    () async {
      await CustomerRepository(db).setProductRate(
        customerId: customerId,
        productId: 'rice',
        unitName: 'Bag',
        pricePaisa: 11500,
      );
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [line()],
          advancePaisa: 5000,
        ),
        idempotencyKey: 'order-advance',
      );
      expect(order, isNotEmpty);
      expect(
        (await db.select(db.stockMovements).get()).where(
          (m) => m.sourceType == 'sales_delivery',
        ),
        isEmpty,
      );
      expect(await sales.advanceFor(customerId), 5000);
      expect(await sales.outstandingFor(customerId), 0);
      expect((await db.select(db.salesInvoices).get()), isEmpty);
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test('invoice due dates are stored only for unpaid balances', () async {
    final dueDate = DateTime(2026, 12, 20);
    final order = await sales.createOrder(
      SalesOrderDraft(
        customerId: customerId,
        lines: [line(qty: quantityScale)],
      ),
      idempotencyKey: 'dated-sale-order',
    );
    final item = (await sales.orderItems(order)).single;
    await sales.postDelivery(
      DeliveryDraft(
        orderId: order,
        quantitiesByOrderItem: {item.id: quantityScale},
        cashReceivedPaisa: 5000,
        dueDate: dueDate,
      ),
      idempotencyKey: 'dated-sale',
    );
    final invoice = (await db.select(db.salesInvoices).getSingle());
    expect(invoice.dueDate?.toLocal(), dueDate);

    final paidOrder = await sales.createOrder(
      SalesOrderDraft(
        customerId: customerId,
        lines: [line(qty: quantityScale)],
      ),
      idempotencyKey: 'paid-sale-order',
    );
    final paidItem = (await sales.orderItems(paidOrder)).single;
    await sales.postDelivery(
      DeliveryDraft(
        orderId: paidOrder,
        quantitiesByOrderItem: {paidItem.id: quantityScale},
        cashReceivedPaisa: 12000,
        dueDate: dueDate,
      ),
      idempotencyKey: 'paid-sale',
    );
    final invoices = await db.select(db.salesInvoices).get();
    expect(
      invoices.firstWhere((row) => row.cashReceivedPaisa == 12000).dueDate,
      null,
    );
    await sales.recordPayment(
      customerId: customerId,
      amountPaisa: 7000,
      idempotencyKey: 'settle-dated-sale',
    );
    expect(
      (await db.select(db.salesInvoices).get()).every(
        (row) => row.dueDate == null,
      ),
      isTrue,
    );
  });

  test(
    'partial mixed-unit delivery posts invoice, WAC, COGS and balanced journals atomically',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [line(qty: 4_000_000, unit: 'Carton', factor: 2_000_000)],
        ),
        idempotencyKey: 'mixed-order',
      );
      final item = (await sales.orderItems(order)).single;
      final stockBefore = (await db.select(db.stockMovements).get())
          .where((m) => m.productId == 'rice')
          .fold<int>(0, (s, m) => s + m.quantityDeltaMicros);
      expect(stockBefore, 10_000_000);
      final delivery = await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: 1_000_000},
          cashReceivedPaisa: 12000,
        ),
        idempotencyKey: 'partial-delivery',
      );
      expect(delivery, isNotEmpty);
      final invoice = (await db.select(db.salesInvoices).getSingle());
      expect(invoice.totalPaisa, 24000);
      expect(invoice.cashReceivedPaisa, 12000);
      final invoiceItem = (await sales.invoiceItems(invoice.id)).single;
      expect(invoiceItem.ratePaisa, 24000);
      expect(invoiceItem.baseQuantityMicros, 2_000_000);
      expect(invoiceItem.costSnapshotPaisa, 20000);
      final movement = (await db.select(db.stockMovements).get()).last;
      expect(movement.quantityDeltaMicros, -2_000_000);
      expect(await sales.outstandingFor(customerId), 12000);
      expect(await sales.verifyReconciliation(), isTrue);
      expect(
        (await db.select(db.auditEvents).get()).where(
          (e) => e.entityId == delivery,
        ),
        isNotEmpty,
      );
      final secondDelivery = await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: 3_000_000},
          cashReceivedPaisa: 24000,
        ),
        idempotencyKey: 'mixed-delivery-two',
      );
      expect(secondDelivery, isNot(delivery));
      expect(await db.select(db.salesInvoices).get(), hasLength(2));
      expect((await db.select(db.salesOrders).getSingle()).status, 'delivered');
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'partial delivery, advance application, later payment and over-delivery rejection',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [line(qty: 3_000_000)],
          advancePaisa: 5000,
        ),
        idempotencyKey: 'partial-order',
      );
      final item = (await sales.orderItems(order)).single;
      await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: 1_000_000},
        ),
        idempotencyKey: 'delivery-one',
      );
      final invoice = (await db.select(db.salesInvoices).getSingle());
      expect(invoice.totalPaisa, 12000);
      expect(invoice.advanceAppliedPaisa, 5000);
      expect(
        await sales.balanceBeforeInvoice(customerId, invoice.invoicedAt),
        0,
      );
      expect(await sales.paidForInvoice(invoice.id), 5000);
      expect(await sales.outstandingFor(customerId), 7000);
      await sales.recordPayment(
        customerId: customerId,
        amountPaisa: 2000,
        idempotencyKey: 'payment-one',
      );
      expect(await sales.outstandingFor(customerId), 5000);
      expect(await sales.paidForInvoice(invoice.id), 5000);
      await expectLater(
        sales.postDelivery(
          DeliveryDraft(
            orderId: order,
            quantitiesByOrderItem: {item.id: 3_000_000},
          ),
          idempotencyKey: 'too-much',
        ),
        throwsA(isA<SalesValidationException>()),
      );
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'cash return and customer credit return preserve invoice cost and only accepted goods restock',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(customerId: customerId, lines: [line(qty: 2_000_000)]),
        idempotencyKey: 'return-order',
      );
      final orderItem = (await sales.orderItems(order)).single;
      await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {orderItem.id: 2_000_000},
          cashReceivedPaisa: 24000,
        ),
        idempotencyKey: 'return-delivery',
      );
      final invoice = (await db.select(db.salesInvoices).getSingle());
      final invoiceItem = (await sales.invoiceItems(invoice.id)).single;
      await sales.postReturn(
        invoiceId: invoice.id,
        lines: [
          SalesReturnLineDraft(
            invoiceItemId: invoiceItem.id,
            quantityMicros: 1_000_000,
          ),
        ],
        reason: 'Customer returned damaged bag',
        goodsAccepted: false,
        cashRefund: true,
        idempotencyKey: 'cash-return',
      );
      expect(
        (await db.select(db.stockMovements).get()).where(
          (m) => m.sourceType == 'sales_return',
        ),
        isEmpty,
      );
      expect(await sales.outstandingFor(customerId), 0);
      await sales.postReturn(
        invoiceId: invoice.id,
        lines: [
          SalesReturnLineDraft(
            invoiceItemId: invoiceItem.id,
            quantityMicros: 1_000_000,
          ),
        ],
        reason: 'Accepted back',
        goodsAccepted: true,
        cashRefund: false,
        idempotencyKey: 'credit-return',
      );
      final returnMovement = (await db.select(db.stockMovements).get()).last;
      expect(returnMovement.sourceType, 'sales_return');
      expect(returnMovement.quantityDeltaMicros, 1_000_000);
      expect(returnMovement.valueDeltaPaisa, 10000);
      expect(await sales.advanceFor(customerId), 12000);
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'delivery failure rolls back invoice, stock, journals, ledger and idempotency',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(customerId: customerId, lines: [line(qty: 20_000_000)]),
        idempotencyKey: 'rollback-order',
      );
      final item = (await sales.orderItems(order)).single;
      final beforeMovements = await db.select(db.stockMovements).get();
      await expectLater(
        sales.postDelivery(
          DeliveryDraft(
            orderId: order,
            quantitiesByOrderItem: {item.id: 20_000_000},
          ),
          idempotencyKey: 'rollback-delivery',
        ),
        throwsA(isA<SalesValidationException>()),
      );
      expect(await db.select(db.salesInvoices).get(), isEmpty);
      expect(await db.select(db.salesDeliveries).get(), isEmpty);
      expect(await db.select(db.stockMovements).get(), beforeMovements);
      expect(
        (await db.select(db.idempotencyRecords).get()).where(
          (e) => e.key == 'rollback-delivery',
        ),
        isEmpty,
      );
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'delivery idempotency prevents duplicate financial and stock posting',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(customerId: customerId, lines: [line(qty: 1_000_000)]),
        idempotencyKey: 'duplicate-order',
      );
      final item = (await sales.orderItems(order)).single;
      final draft = DeliveryDraft(
        orderId: order,
        quantitiesByOrderItem: {item.id: 1_000_000},
        cashReceivedPaisa: 12000,
      );
      final first = await sales.postDelivery(
        draft,
        idempotencyKey: 'duplicate-delivery',
      );
      final retry = await sales.postDelivery(
        draft,
        idempotencyKey: 'duplicate-delivery',
      );
      expect(retry, first);
      expect(await db.select(db.salesInvoices).get(), hasLength(1));
      expect(
        (await db.select(db.stockMovements).get()).where(
          (m) => m.sourceType == 'sales_delivery',
        ),
        hasLength(1),
      );
      await expectLater(
        sales.postDelivery(
          DeliveryDraft(
            orderId: order,
            quantitiesByOrderItem: {item.id: 500_000},
          ),
          idempotencyKey: 'duplicate-delivery',
        ),
        throwsA(isA<SalesValidationException>()),
      );
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'draft order is non-posting and cancellation retains received advance',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [line(qty: 1_000_000)],
          advancePaisa: 2000,
          isDraft: true,
        ),
        idempotencyKey: 'draft-order',
      );
      final item = (await sales.orderItems(order)).single;
      expect((await db.select(db.salesOrders).getSingle()).status, 'draft');
      expect(await db.select(db.salesInvoices).get(), isEmpty);
      await expectLater(
        sales.postDelivery(
          DeliveryDraft(
            orderId: order,
            quantitiesByOrderItem: {item.id: 1_000_000},
          ),
          idempotencyKey: 'draft-delivery',
        ),
        throwsA(isA<SalesValidationException>()),
      );
      await sales.cancelOrder(
        order,
        reason: 'Customer postponed order',
        idempotencyKey: 'draft-cancel',
      );
      expect((await db.select(db.salesOrders).getSingle()).status, 'cancelled');
      expect(await sales.advanceFor(customerId), 2000);
      expect(await db.select(db.salesInvoices).get(), isEmpty);
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'draft can be confirmed before delivery and only delivery creates invoice',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [line(qty: 1_000_000)],
          isDraft: true,
        ),
        idempotencyKey: 'confirmable-draft',
      );
      await sales.confirmOrder(order, idempotencyKey: 'confirm-draft');
      expect((await db.select(db.salesOrders).getSingle()).status, 'confirmed');
      expect(await db.select(db.salesInvoices).get(), isEmpty);
      final item = (await sales.orderItems(order)).single;
      await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: 1_000_000},
          cashReceivedPaisa: 12000,
        ),
        idempotencyKey: 'confirmed-delivery',
      );
      expect(await db.select(db.salesInvoices).get(), hasLength(1));
      expect((await db.select(db.salesOrders).getSingle()).status, 'delivered');
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'immediate invoice reversal restores stock and balances journals',
    () async {
      final order = await sales.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [line(qty: quantityScale)],
        ),
        idempotencyKey: 'undo-sale-order',
      );
      final item = (await sales.orderItems(order)).single;
      await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: quantityScale},
          cashReceivedPaisa: 12000,
        ),
        idempotencyKey: 'undo-sale-delivery',
      );
      final invoice = (await db.select(db.salesInvoices).getSingle());

      await sales.reverseInvoice(
        invoice.id,
        reason: 'Immediate undo',
        idempotencyKey: 'undo-sale-invoice',
      );

      final stock = (await db.select(db.stockMovements).get())
          .where((movement) => movement.productId == 'rice')
          .fold<int>(0, (sum, movement) => sum + movement.quantityDeltaMicros);
      expect(stock, 10 * quantityScale);
      expect(
        (await db.select(db.auditEvents).get()).any(
          (event) =>
              event.entityType == 'sales_invoice' &&
              event.entityId == invoice.id &&
              event.action == 'reversed',
        ),
        isTrue,
      );
      expect(await sales.outstandingFor(customerId), 0);
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test('invoice reversal is rejected after later stock activity', () async {
    final order = await sales.createOrder(
      SalesOrderDraft(
        customerId: customerId,
        lines: [line(qty: quantityScale)],
      ),
      idempotencyKey: 'unsafe-undo-order',
    );
    final item = (await sales.orderItems(order)).single;
    await sales.postDelivery(
      DeliveryDraft(
        orderId: order,
        quantitiesByOrderItem: {item.id: quantityScale},
      ),
      idempotencyKey: 'unsafe-undo-delivery',
    );
    final invoice = (await db.select(db.salesInvoices).getSingle());
    final supplierId = (await db.select(db.suppliers).getSingle()).id;
    await PurchaseRepository(db).postReceipt(
      PurchaseReceiptDraft(
        supplierId: supplierId,
        invoiceNumber: 'LATER-STOCK',
        freightPaisa: 0,
        cashPaidPaisa: 0,
        lines: [
          PurchaseLineDraft(
            productId: 'rice',
            unitName: 'Bag',
            unitFactorMicros: quantityScale,
            quantityMicros: quantityScale,
            ratePaisa: 9000,
          ),
        ],
      ),
      idempotencyKey: 'later-stock',
    );

    await expectLater(
      sales.reverseInvoice(
        invoice.id,
        reason: 'Immediate undo',
        idempotencyKey: 'unsafe-undo-invoice',
      ),
      throwsA(isA<SalesValidationException>()),
    );
    expect(
      (await db.select(db.auditEvents).get()).any(
        (event) =>
            event.entityType == 'sales_invoice' &&
            event.entityId == invoice.id &&
            event.action == 'reversed',
      ),
      isFalse,
    );
    expect(await sales.verifyReconciliation(), isTrue);
  });

  test('customer payment reversal restores the receivable balance', () async {
    final order = await sales.createOrder(
      SalesOrderDraft(
        customerId: customerId,
        lines: [line(qty: quantityScale)],
      ),
      idempotencyKey: 'payment-undo-order',
    );
    final item = (await sales.orderItems(order)).single;
    await sales.postDelivery(
      DeliveryDraft(
        orderId: order,
        quantitiesByOrderItem: {item.id: quantityScale},
      ),
      idempotencyKey: 'payment-undo-delivery',
    );
    final paymentId = await sales.recordPayment(
      customerId: customerId,
      amountPaisa: 3000,
      idempotencyKey: 'payment-undo-post',
    );

    await sales.reversePayment(
      paymentId,
      reason: 'Immediate undo',
      idempotencyKey: 'payment-undo-reversal',
    );

    expect(await sales.outstandingFor(customerId), 12000);
    expect(await sales.verifyReconciliation(), isTrue);
  });

  test(
    'credit limit rejects credit delivery atomically and permits full cash sale',
    () async {
      await CustomerRepository(db).save(
        const CustomerDraft(
          shopName: 'City Store',
          contactName: 'Sara',
          phone: '03000000001',
          address: 'Main road',
          market: 'Central',
          creditLimitPaisa: 1000,
          notes: null,
          isActive: true,
        ),
        id: customerId,
      );
      final order = await sales.createOrder(
        SalesOrderDraft(customerId: customerId, lines: [line(qty: 1_000_000)]),
        idempotencyKey: 'limit-order',
      );
      final item = (await sales.orderItems(order)).single;
      await expectLater(
        sales.postDelivery(
          DeliveryDraft(
            orderId: order,
            quantitiesByOrderItem: {item.id: 1_000_000},
          ),
          idempotencyKey: 'limit-blocked',
        ),
        throwsA(isA<SalesValidationException>()),
      );
      expect(await db.select(db.salesInvoices).get(), isEmpty);
      expect(await db.select(db.salesDeliveries).get(), isEmpty);
      await sales.postDelivery(
        DeliveryDraft(
          orderId: order,
          quantitiesByOrderItem: {item.id: 1_000_000},
          cashReceivedPaisa: 12000,
        ),
        idempotencyKey: 'limit-cash',
      );
      expect(await sales.outstandingFor(customerId), 0);
      expect(await sales.verifyReconciliation(), isTrue);
    },
  );

  test(
    'file-backed sales posting and accounting survive SQLite reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-sales-file-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}sales.sqlite',
      );
      final persisted = LocalDatabase(NativeDatabase(file));
      var closed = false;
      try {
        await CustomerRepository(persisted).save(
          const CustomerDraft(
            shopName: 'Persistent Buyer',
            contactName: 'Rida',
            phone: null,
            address: null,
            market: null,
            creditLimitPaisa: null,
            notes: null,
            isActive: true,
          ),
        );
        final buyer =
            (await persisted.select(persisted.customers).getSingle()).id;
        await persisted
            .into(persisted.products)
            .insert(
              ProductsCompanion.insert(
                id: 'persistent-sale-product',
                name: 'Tea',
                sku: 'TEA-PERSIST',
                purchasePricePaisa: 5000,
                sellingPricePaisa: 7000,
                baseUnit: 'Box',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
              ),
            );
        await SupplierRepository(persisted).save(
          const SupplierDraft(
            name: 'Persistent vendor',
            contactName: null,
            phone: null,
            address: null,
            market: null,
            notes: null,
            isActive: true,
          ),
        );
        final vendor =
            (await persisted.select(persisted.suppliers).getSingle()).id;
        await PurchaseRepository(persisted).postReceipt(
          PurchaseReceiptDraft(
            supplierId: vendor,
            invoiceNumber: 'TEA-GRN',
            freightPaisa: 0,
            cashPaidPaisa: 0,
            lines: const [
              PurchaseLineDraft(
                productId: 'persistent-sale-product',
                unitName: 'Box',
                unitFactorMicros: quantityScale,
                quantityMicros: 2_000_000,
                ratePaisa: 5000,
              ),
            ],
          ),
          idempotencyKey: 'persisted-tea-receipt',
        );
        final repo = SalesRepository(persisted);
        final order = await repo.createOrder(
          SalesOrderDraft(
            customerId: buyer,
            lines: const [
              SalesLineDraft(
                productId: 'persistent-sale-product',
                unitName: 'Box',
                unitFactorMicros: quantityScale,
                quantityMicros: 1_000_000,
                ratePaisa: 7000,
              ),
            ],
          ),
          idempotencyKey: 'persisted-tea-order',
        );
        final item = (await repo.orderItems(order)).single;
        await repo.postDelivery(
          DeliveryDraft(
            orderId: order,
            quantitiesByOrderItem: {item.id: 1_000_000},
            cashReceivedPaisa: 7000,
          ),
          idempotencyKey: 'persisted-tea-delivery',
        );
        await persisted.close();
        closed = true;
        final reopened = LocalDatabase(NativeDatabase(file));
        try {
          expect(
            await reopened.select(reopened.salesOrders).get(),
            hasLength(1),
          );
          expect(
            await reopened.select(reopened.salesInvoices).get(),
            hasLength(1),
          );
          expect(
            (await reopened.select(reopened.salesInvoiceItems).getSingle())
                .costSnapshotPaisa,
            5000,
          );
          expect(
            (await reopened.select(reopened.salesDeliveries).getSingle())
                .validationState,
            'pending_server_validation',
          );
          expect(
            await SalesRepository(reopened).verifyReconciliation(),
            isTrue,
          );
        } finally {
          await reopened.close();
        }
      } finally {
        if (!closed) await persisted.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
