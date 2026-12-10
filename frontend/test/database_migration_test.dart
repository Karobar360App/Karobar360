import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/customers/customer_repository.dart';
import 'package:saeed_traders/features/suppliers/supplier_repository.dart';

class _LegacyVersionOneDatabase extends LocalDatabase {
  _LegacyVersionOneDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createTable(products);
      await m.createTable(productUnits);
    },
    beforeOpen: (_) async => customStatement('PRAGMA foreign_keys = ON'),
  );
}

class _VersionFourDatabase extends LocalDatabase {
  _VersionFourDatabase(super.executor);
  @override
  int get schemaVersion => 4;
}

class _VersionFiveDatabase extends LocalDatabase {
  _VersionFiveDatabase(super.executor);
  @override
  int get schemaVersion => 5;
}

class _VersionSixDatabase extends LocalDatabase {
  _VersionSixDatabase(super.executor);
  @override
  int get schemaVersion => 6;
}

class _VersionSevenDatabase extends LocalDatabase {
  _VersionSevenDatabase(super.executor);
  @override
  int get schemaVersion => 7;
}

class _VersionNineDatabase extends LocalDatabase {
  _VersionNineDatabase(super.executor);
  @override
  int get schemaVersion => 9;
}

class _VersionTenDatabase extends LocalDatabase {
  _VersionTenDatabase(super.executor);
  @override
  int get schemaVersion => 10;
}

void main() {
  test(
    'v10 custom item migration preserves products and posted invoice lines',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-v11-migration-',
      );
      final file = File('${directory.path}${Platform.pathSeparator}v10.sqlite');
      final timestamp = DateTime.utc(2026, 12, 1);
      final legacy = _VersionTenDatabase(NativeDatabase(file));
      await CustomerRepository(legacy).save(
        const CustomerDraft(
          shopName: 'Saved customer',
          contactName: null,
          phone: null,
          address: null,
          market: null,
          creditLimitPaisa: null,
          notes: null,
          isActive: true,
        ),
      );
      final customer = await legacy.select(legacy.customers).getSingle();
      await legacy
          .into(legacy.products)
          .insert(
            ProductsCompanion.insert(
              id: 'legacy-product',
              name: 'Saved product',
              sku: 'LEGACY-1',
              purchasePricePaisa: 2500,
              sellingPricePaisa: 5000,
              baseUnit: 'Piece',
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.salesOrders)
          .insert(
            SalesOrdersCompanion.insert(
              id: 'legacy-order',
              number: 'SO-LEGACY',
              customerId: customer.id,
              orderedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.salesOrderItems)
          .insert(
            SalesOrderItemsCompanion.insert(
              id: 'legacy-order-item',
              orderId: 'legacy-order',
              productId: 'legacy-product',
              unitName: 'Piece',
              unitFactorMicros: quantityScale,
              quantityMicros: quantityScale,
              ratePaisa: 5000,
            ),
          );
      await legacy
          .into(legacy.salesDeliveries)
          .insert(
            SalesDeliveriesCompanion.insert(
              id: 'legacy-delivery',
              number: 'DC-LEGACY',
              orderId: 'legacy-order',
              customerId: customer.id,
              deliveredAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.salesInvoices)
          .insert(
            SalesInvoicesCompanion.insert(
              id: 'legacy-invoice',
              number: 'SI-LEGACY',
              deliveryId: 'legacy-delivery',
              orderId: 'legacy-order',
              customerId: customer.id,
              subtotalPaisa: 5000,
              discountPaisa: 0,
              totalPaisa: 5000,
              cashReceivedPaisa: 5000,
              advanceAppliedPaisa: 0,
              invoicedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.salesInvoiceItems)
          .insert(
            SalesInvoiceItemsCompanion.insert(
              id: 'legacy-invoice-item',
              invoiceId: 'legacy-invoice',
              orderItemId: 'legacy-order-item',
              productId: 'legacy-product',
              unitName: 'Piece',
              unitFactorMicros: quantityScale,
              quantityMicros: quantityScale,
              baseQuantityMicros: quantityScale,
              ratePaisa: 5000,
              discountPaisa: 0,
              costSnapshotPaisa: 2500,
            ),
          );

      for (final column in [
        'products.is_service',
        'products.custom_tag',
        'products.custom_fields_json',
        'sales_order_items.custom_tag',
        'sales_order_items.custom_fields_json',
        'sales_invoice_items.custom_tag',
        'sales_invoice_items.custom_fields_json',
      ]) {
        final parts = column.split('.');
        await legacy.customStatement(
          'ALTER TABLE ${parts[0]} DROP COLUMN ${parts[1]}',
        );
      }
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        final product = await upgraded.select(upgraded.products).getSingle();
        final orderItem = await upgraded
            .select(upgraded.salesOrderItems)
            .getSingle();
        final invoiceItem = await upgraded
            .select(upgraded.salesInvoiceItems)
            .getSingle();

        expect(product.name, 'Saved product');
        expect(product.isService, isFalse);
        expect(product.customTag, null);
        expect(product.customFieldsJson, '{}');
        expect(orderItem.ratePaisa, 5000);
        expect(orderItem.customTag, null);
        expect(orderItem.customFieldsJson, '{}');
        expect(invoiceItem.costSnapshotPaisa, 2500);
        expect(invoiceItem.customTag, null);
        expect(invoiceItem.customFieldsJson, '{}');
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'v9 due-date migration preserves existing invoice and receipt balances',
    () async {
      final directory = await Directory.systemTemp.createTemp('saeed-v10-');
      final file = File('${directory.path}${Platform.pathSeparator}v9.sqlite');
      final timestamp = DateTime.utc(2026, 12, 1);
      final legacy = _VersionNineDatabase(NativeDatabase(file));
      final customerRepository = CustomerRepository(legacy);
      final supplierRepository = SupplierRepository(legacy);
      await customerRepository.save(
        const CustomerDraft(
          shopName: 'Saved customer',
          contactName: null,
          phone: null,
          address: null,
          market: null,
          creditLimitPaisa: null,
          notes: null,
          isActive: true,
        ),
      );
      await supplierRepository.save(
        const SupplierDraft(
          name: 'Saved supplier',
          contactName: null,
          phone: null,
          address: null,
          market: null,
          notes: null,
          isActive: true,
        ),
      );
      final customer = await legacy.select(legacy.customers).getSingle();
      final supplier = await legacy.select(legacy.suppliers).getSingle();
      await legacy
          .into(legacy.salesOrders)
          .insert(
            SalesOrdersCompanion.insert(
              id: 'v9-order',
              number: 'SO-V9',
              customerId: customer.id,
              orderedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.salesDeliveries)
          .insert(
            SalesDeliveriesCompanion.insert(
              id: 'v9-delivery',
              number: 'SD-V9',
              orderId: 'v9-order',
              customerId: customer.id,
              deliveredAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.salesInvoices)
          .insert(
            SalesInvoicesCompanion.insert(
              id: 'v9-invoice',
              number: 'SI-V9',
              deliveryId: 'v9-delivery',
              orderId: 'v9-order',
              customerId: customer.id,
              subtotalPaisa: 5000,
              discountPaisa: 0,
              totalPaisa: 5000,
              cashReceivedPaisa: 1000,
              advanceAppliedPaisa: 0,
              invoicedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.customerLedgerEntries)
          .insert(
            CustomerLedgerEntriesCompanion.insert(
              id: 'v9-customer-ledger',
              customerId: customer.id,
              sourceType: 'sales_invoice',
              sourceId: 'v9-invoice',
              receivableDeltaPaisa: const Value(4000),
              occurredAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.purchaseReceipts)
          .insert(
            PurchaseReceiptsCompanion.insert(
              id: 'v9-receipt',
              supplierId: supplier.id,
              invoiceNumber: 'PUR-V9',
              totalPaisa: 7200,
              freightPaisa: 0,
              discountPaisa: 0,
              cashPaidPaisa: 2000,
              advancesAppliedPaisa: 0,
              receivedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: 'v9-supplier-ledger',
              supplierId: supplier.id,
              sourceType: 'purchase_receipt',
              sourceId: 'v9-receipt',
              payableDeltaPaisa: const Value(5200),
              occurredAt: timestamp,
            ),
          );
      await legacy.customStatement(
        'ALTER TABLE sales_invoices DROP COLUMN due_date',
      );
      await legacy.customStatement(
        'ALTER TABLE purchase_receipts DROP COLUMN due_date',
      );
      for (final column in [
        'products.is_service',
        'products.custom_tag',
        'products.custom_fields_json',
        'sales_order_items.custom_tag',
        'sales_order_items.custom_fields_json',
        'sales_invoice_items.custom_tag',
        'sales_invoice_items.custom_fields_json',
      ]) {
        final parts = column.split('.');
        await legacy.customStatement(
          'ALTER TABLE ${parts[0]} DROP COLUMN ${parts[1]}',
        );
      }
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        final invoice = await upgraded
            .select(upgraded.salesInvoices)
            .getSingle();
        final receipt = await upgraded
            .select(upgraded.purchaseReceipts)
            .getSingle();
        expect(invoice.id, 'v9-invoice');
        expect(invoice.totalPaisa, 5000);
        expect(invoice.dueDate, null);
        expect(receipt.id, 'v9-receipt');
        expect(receipt.totalPaisa, 7200);
        expect(receipt.dueDate, null);
        expect(
          (await upgraded.select(upgraded.customerLedgerEntries).getSingle())
              .receivableDeltaPaisa,
          4000,
        );
        expect(
          (await upgraded.select(upgraded.supplierLedgerEntries).getSingle())
              .payableDeltaPaisa,
          5200,
        );
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'v7 default branding is cleared so onboarding can collect the owner name',
    () async {
      final directory = await Directory.systemTemp.createTemp('karobar-v7-');
      final file = File('${directory.path}${Platform.pathSeparator}v7.sqlite');
      final legacy = _VersionSevenDatabase(NativeDatabase(file));
      await legacy.customStatement(
        "UPDATE local_business_profile SET business_id = 'legacy-saeed-traders', name = 'Saeed Traders', onboarding_complete = 1 WHERE id = 'current'",
      );
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        final profile = await upgraded
            .select(upgraded.localBusinessProfile)
            .getSingle();
        expect(profile.name, isEmpty);
        expect(profile.onboardingComplete, isFalse);
        expect(profile.businessId, 'legacy-local-business');
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'v5 financial migration preserves customer, supplier, product and ledger records',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-v6-migration-',
      );
      final file = File('${directory.path}${Platform.pathSeparator}v5.sqlite');
      final legacy = _VersionFiveDatabase(NativeDatabase(file));
      await CustomerRepository(legacy).save(
        const CustomerDraft(
          shopName: 'Saved Shop',
          contactName: null,
          phone: null,
          address: null,
          market: null,
          creditLimitPaisa: null,
          notes: null,
          isActive: true,
        ),
      );
      await SupplierRepository(legacy).save(
        const SupplierDraft(
          name: 'Saved Supplier',
          contactName: null,
          phone: null,
          address: null,
          market: null,
          notes: null,
          isActive: true,
        ),
      );
      await legacy
          .into(legacy.products)
          .insert(
            ProductsCompanion.insert(
              id: 'saved-v5-product',
              name: 'Saved Product',
              sku: 'SAVED-5',
              purchasePricePaisa: 1200,
              sellingPricePaisa: 1500,
              baseUnit: 'Piece',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          );
      final supplier = (await legacy.select(legacy.suppliers).getSingle());
      await legacy
          .into(legacy.supplierLedgerEntries)
          .insert(
            SupplierLedgerEntriesCompanion.insert(
              id: 'saved-v5-ledger',
              supplierId: supplier.id,
              sourceType: 'historic',
              sourceId: 'historic-1',
              payableDeltaPaisa: const Value(4567),
              occurredAt: DateTime.utc(2026, 1, 1),
            ),
          );
      await legacy.customStatement('DROP TABLE payment_allocations');
      await legacy.customStatement('DROP TABLE financial_entries');
      await legacy.customStatement('DROP TABLE financial_accounts');
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        expect(
          (await upgraded.select(upgraded.customers).getSingle()).shopName,
          'Saved Shop',
        );
        expect(
          (await upgraded.select(upgraded.suppliers).getSingle()).name,
          'Saved Supplier',
        );
        expect(
          (await upgraded.select(upgraded.products).getSingle())
              .purchasePricePaisa,
          1200,
        );
        expect(
          (await upgraded.select(upgraded.supplierLedgerEntries).getSingle())
              .payableDeltaPaisa,
          4567,
        );
        expect(
          (await upgraded.select(upgraded.financialAccounts).getSingle())
              .ledgerCode,
          'cash',
        );
        expect(await upgraded.select(upgraded.financialEntries).get(), isEmpty);
        expect(
          await upgraded.select(upgraded.paymentAllocations).get(),
          isEmpty,
        );
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'v6 upgrade attaches a local business profile without changing existing products',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-v7-migration-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}migration-v6.sqlite',
      );
      final legacy = _VersionSixDatabase(NativeDatabase(file));
      await legacy
          .into(legacy.products)
          .insert(
            ProductsCompanion.insert(
              id: 'v6-existing-product',
              name: 'Historic Stock',
              sku: 'V6-KEEP',
              purchasePricePaisa: 4321,
              sellingPricePaisa: 5678,
              baseUnit: 'Piece',
              createdAt: DateTime.utc(2026, 1),
              updatedAt: DateTime.utc(2026, 1),
            ),
          );
      await legacy
          .into(legacy.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: 'v6-stock-movement',
              productId: 'v6-existing-product',
              sourceType: 'historic_receipt',
              sourceId: 'v6-receipt-1',
              quantityDeltaMicros: 2000000,
              valueDeltaPaisa: 8642,
              averageCostPaisaPerUnitMicros: 4321000000,
              occurredAt: DateTime.utc(2026, 1, 2),
            ),
          );
      await legacy
          .into(legacy.financialEntries)
          .insert(
            FinancialEntriesCompanion.insert(
              id: 'v6-financial-entry',
              kind: 'expense',
              amountPaisa: 2500,
              category: const Value('rent'),
              occurredAt: DateTime.utc(2026, 1, 3),
            ),
          );
      await legacy.customStatement('DROP TABLE local_business_profile');
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        final product = await (upgraded.select(
          upgraded.products,
        )..where((row) => row.id.equals('v6-existing-product'))).getSingle();
        final profile = await upgraded
            .select(upgraded.localBusinessProfile)
            .getSingle();
        expect(product.sku, 'V6-KEEP');
        expect(product.sellingPricePaisa, 5678);
        expect(
          (await upgraded.select(upgraded.stockMovements).getSingle())
              .valueDeltaPaisa,
          8642,
        );
        expect(
          (await upgraded.select(upgraded.financialEntries).getSingle())
              .amountPaisa,
          2500,
        );
        expect(profile.name, isEmpty);
        expect(profile.businessId, 'legacy-local-business');
        expect(profile.onboardingComplete, isFalse);
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'supplier and shop records persist after closing and reopening SQLite',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-record-persistence-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}business.sqlite',
      );
      final database = LocalDatabase(NativeDatabase(file));
      await SupplierRepository(database).save(
        const SupplierDraft(
          name: 'Persistent Supplier',
          contactName: 'Rashid',
          phone: '03000000001',
          address: 'Depot',
          market: 'Main Market',
          notes: 'Persistent supplier notes',
          isActive: true,
        ),
      );
      await CustomerRepository(database).save(
        const CustomerDraft(
          shopName: 'Persistent Shop',
          contactName: 'Amina',
          phone: '03000000002',
          address: 'Shop Road',
          market: 'Old Market',
          creditLimitPaisa: 987650,
          notes: 'Persistent customer notes',
          isActive: true,
        ),
      );
      await database
          .into(database.products)
          .insert(
            ProductsCompanion.insert(
              id: 'persisted-product',
              name: 'Persistent Product',
              sku: 'PERSIST-1',
              purchasePricePaisa: 5000,
              sellingPricePaisa: 8000,
              baseUnit: 'Piece',
              createdAt: DateTime.utc(2026, 12, 1),
              updatedAt: DateTime.utc(2026, 12, 1),
            ),
          );
      final persistedCustomer =
          (await database.select(database.customers).get()).single;
      await CustomerRepository(database).setProductRate(
        customerId: persistedCustomer.id,
        productId: 'persisted-product',
        unitName: 'Piece',
        pricePaisa: 12345,
      );
      await database.close();

      final reopened = LocalDatabase(NativeDatabase(file));
      try {
        final supplier =
            (await reopened.select(reopened.suppliers).get()).single;
        final customer =
            (await reopened.select(reopened.customers).get()).single;
        expect(supplier.name, 'Persistent Supplier');
        expect(supplier.notes, 'Persistent supplier notes');
        expect(customer.shopName, 'Persistent Shop');
        expect(customer.creditLimitPaisa, 987650);
        expect(customer.notes, 'Persistent customer notes');
        final price =
            (await reopened.select(reopened.customerProductPrices).get())
                .single;
        expect(price.pricePaisa, 12345);
      } finally {
        await reopened.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'version 1 data and opening stock survive upgrade to version 5 exactly once',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-drift-migration-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}migration.sqlite',
      );
      final timestamp = DateTime.utc(2026, 12, 1);

      final legacy = _LegacyVersionOneDatabase(NativeDatabase(file));
      await legacy
          .into(legacy.products)
          .insert(
            ProductsCompanion.insert(
              id: 'existing-product',
              name: 'Existing Flour',
              sku: 'FLOUR-OLD',
              category: const Value('Grocery'),
              purchasePricePaisa: 10000,
              sellingPricePaisa: 12000,
              baseUnit: 'Bag',
              openingStockMicros: const Value(50000000),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.productUnits)
          .insert(
            ProductUnitsCompanion.insert(
              id: 'old-sack',
              productId: 'existing-product',
              name: 'Sack',
              baseUnitsMicros: 50000000,
            ),
          );
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        expect(await upgraded.select(upgraded.suppliers).get(), isEmpty);
        expect(await upgraded.select(upgraded.customers).get(), isEmpty);
        final original = await (upgraded.select(
          upgraded.products,
        )..where((row) => row.id.equals('existing-product'))).getSingle();
        expect(original.name, 'Existing Flour');
        expect(original.openingStockMicros, 50000000);
        final oldUnit = (await (upgraded.select(
          upgraded.productUnits,
        )..where((row) => row.id.equals('old-sack'))).getSingle());
        expect(oldUnit.baseUnitsMicros, 50000000);
        expect(
          await upgraded.select(upgraded.customerProductPrices).get(),
          isEmpty,
        );
        expect(
          await upgraded.select(upgraded.customerCategoryPrices).get(),
          isEmpty,
        );
        final migratedMovement = await (upgraded.select(
          upgraded.stockMovements,
        )..where((row) => row.productId.equals('existing-product'))).get();
        expect(migratedMovement, hasLength(1));
        expect(migratedMovement.single.sourceType, 'opening_stock');
        expect(migratedMovement.single.quantityDeltaMicros, 50000000);
        expect(migratedMovement.single.valueDeltaPaisa, 500000);
        final openingJournal = await (upgraded.select(
          upgraded.journalEntries,
        )..where((row) => row.sourceType.equals('opening_stock'))).get();
        expect(openingJournal, hasLength(1));
        final openingLines =
            await (upgraded.select(upgraded.journalLines)..where(
                  (row) => row.journalId.equals(openingJournal.single.id),
                ))
                .get();
        expect(
          openingLines.fold<int>(0, (sum, row) => sum + row.debitPaisa),
          500000,
        );
        expect(
          openingLines.fold<int>(0, (sum, row) => sum + row.creditPaisa),
          500000,
        );
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'version 4 purchase history survives additive v5 sales migration',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-v5-migration-',
      );
      final file = File('${directory.path}${Platform.pathSeparator}v4.sqlite');
      final timestamp = DateTime.utc(2026, 12, 5);
      final legacy = _VersionFourDatabase(NativeDatabase(file));
      await SupplierRepository(legacy).save(
        const SupplierDraft(
          name: 'V3 Supplier',
          contactName: null,
          phone: null,
          address: null,
          market: null,
          notes: null,
          isActive: true,
        ),
      );
      await legacy
          .into(legacy.products)
          .insert(
            ProductsCompanion.insert(
              id: 'v3-product',
              name: 'V3 Product',
              sku: 'V3-1',
              purchasePricePaisa: 100,
              sellingPricePaisa: 120,
              baseUnit: 'Piece',
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.purchaseReceipts)
          .insert(
            PurchaseReceiptsCompanion.insert(
              id: 'v3-receipt',
              supplierId:
                  (await legacy.select(legacy.suppliers).getSingle()).id,
              invoiceNumber: 'V3-INV',
              totalPaisa: 100,
              freightPaisa: 0,
              discountPaisa: 0,
              cashPaidPaisa: 100,
              advancesAppliedPaisa: 0,
              receivedAt: timestamp,
            ),
          );
      await legacy
          .into(legacy.purchaseReturns)
          .insert(
            PurchaseReturnsCompanion.insert(
              id: 'v3-return',
              supplierId:
                  (await legacy.select(legacy.suppliers).getSingle()).id,
              receiptId: 'v3-receipt',
              reason: 'Old return',
              creditPaisa: 0,
              returnedAt: timestamp,
            ),
          );
      for (final table in [
        'payment_allocations',
        'financial_entries',
        'financial_accounts',
        'sales_return_items',
        'sales_returns',
        'customer_ledger_entries',
        'sales_invoice_items',
        'sales_invoices',
        'sales_deliveries',
        'sales_order_items',
        'sales_orders',
      ]) {
        await legacy.customStatement('DROP TABLE $table');
      }
      await legacy.close();

      final upgraded = LocalDatabase(NativeDatabase(file));
      try {
        final preserved = await (upgraded.select(
          upgraded.purchaseReturns,
        )..where((row) => row.id.equals('v3-return'))).getSingle();
        expect(preserved.reason, 'Old return');
        expect(preserved.cashRefund, isFalse);
        expect(
          await upgraded.select(upgraded.purchaseReceipts).get(),
          hasLength(1),
        );
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
