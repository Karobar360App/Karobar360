import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/customers/customer_repository.dart';
import 'package:saeed_traders/features/payments/financial_repository.dart';
import 'package:saeed_traders/features/purchases/purchase_repository.dart';
import 'package:saeed_traders/features/suppliers/supplier_repository.dart';

void main() {
  late LocalDatabase db;
  late FinancialRepository finance;
  late String customerId;
  late String supplierId;
  late String cashId;

  setUp(() async {
    db = LocalDatabase(NativeDatabase.memory());
    finance = FinancialRepository(db);
    await CustomerRepository(db).save(
      const CustomerDraft(
        shopName: 'Khata Shop',
        contactName: null,
        phone: null,
        address: null,
        market: null,
        creditLimitPaisa: null,
        notes: null,
        isActive: true,
      ),
    );
    customerId = (await db.select(db.customers).getSingle()).id;
    await SupplierRepository(db).save(
      const SupplierDraft(
        name: 'Khata Supplier',
        contactName: null,
        phone: null,
        address: null,
        market: null,
        notes: null,
        isActive: true,
      ),
    );
    supplierId = (await db.select(db.suppliers).getSingle()).id;
    cashId = (await db.select(db.financialAccounts).getSingle()).id;
  });

  tearDown(() => db.close());

  test(
    'exact customer collections settle old udhaar then keep excess separate as advance',
    () async {
      await finance.openAccountBalance(
        accountId: cashId,
        amountPaisa: 100000,
        reason: 'Cash counted',
        idempotencyKey: 'opening-cash',
      );
      await finance.postOpeningBalance(
        partyType: 'customer',
        partyId: customerId,
        amountPaisa: 10005,
        reason: 'Verified old khata',
        idempotencyKey: 'opening-customer',
      );
      await finance.recordCustomerPayment(
        customerId: customerId,
        accountId: cashId,
        method: 'cash',
        amountPaisa: 3000,
        idempotencyKey: 'customer-partial',
      );
      final walletId = await finance.createAccount(
        name: 'Shop JazzCash',
        kind: 'jazzcash',
      );
      await finance.recordCustomerPayment(
        customerId: customerId,
        accountId: walletId,
        method: 'jazzcash',
        amountPaisa: 9000,
        idempotencyKey: 'customer-overpay',
      );

      final ledger = await db.select(db.customerLedgerEntries).get();
      expect(ledger.fold<int>(0, (s, e) => s + e.receivableDeltaPaisa), 0);
      expect(ledger.fold<int>(0, (s, e) => s + e.advanceDeltaPaisa), 1995);
      expect(await finance.accountBalance(cashId), 103000);
      expect(await finance.accountBalance(walletId), 9000);
      expect(
        await (db.select(
          db.journalLines,
        )..where((line) => line.accountCode.equals('sales_revenue'))).get(),
        isEmpty,
      );
      expect(await finance.verifyReconciliation(), isTrue);
      final entry = (await db.select(db.financialEntries).get()).firstWhere(
        (e) => e.kind == 'customer_payment',
      );
      expect(entry.validationState, 'pending_server_validation');
    },
  );

  test(
    'supplier payments settle opening payable and preserve supplier advance',
    () async {
      await finance.openAccountBalance(
        accountId: cashId,
        amountPaisa: 50000,
        reason: 'Till counted',
        idempotencyKey: 'opening-cash',
      );
      final bankId = await finance.createAccount(
        name: 'Cheque Bank',
        kind: 'bank',
      );
      await finance.openAccountBalance(
        accountId: bankId,
        amountPaisa: 50000,
        reason: 'Bank statement',
        idempotencyKey: 'opening-bank',
      );
      await finance.postOpeningBalance(
        partyType: 'supplier',
        partyId: supplierId,
        amountPaisa: 5000,
        reason: 'Supplier statement',
        idempotencyKey: 'opening-supplier',
      );
      await finance.recordSupplierPayment(
        supplierId: supplierId,
        accountId: bankId,
        method: 'cheque',
        amountPaisa: 6000,
        idempotencyKey: 'supplier-settle',
      );
      final ledger = await db.select(db.supplierLedgerEntries).get();
      expect(ledger.fold<int>(0, (s, e) => s + e.payableDeltaPaisa), 0);
      expect(ledger.fold<int>(0, (s, e) => s + e.advanceDeltaPaisa), 1000);
      expect(await finance.accountBalance(bankId), 44000);
      expect(await finance.verifyReconciliation(), isTrue);
    },
  );

  test(
    'transfers are balance sheet movements and expense reversals are auditable',
    () async {
      await finance.openAccountBalance(
        accountId: cashId,
        amountPaisa: 20000,
        reason: 'Counted opening cash',
        idempotencyKey: 'opening-cash',
      );
      final bankId = await finance.createAccount(
        name: 'Main Bank',
        kind: 'bank',
      );
      await finance.transfer(
        fromAccountId: cashId,
        toAccountId: bankId,
        amountPaisa: 5000,
        idempotencyKey: 'transfer-one',
      );
      expect(await finance.accountBalance(cashId), 15000);
      expect(await finance.accountBalance(bankId), 5000);
      final expenseId = await finance.recordExpense(
        accountId: bankId,
        category: 'rent',
        amountPaisa: 1200,
        notes: 'Shop rent',
        idempotencyKey: 'rent-one',
      );
      expect(await finance.accountBalance(bankId), 3800);
      await finance.reverse(
        expenseId,
        reason: 'Wrong amount entered',
        idempotencyKey: 'rent-reversal',
      );
      expect(await finance.accountBalance(bankId), 5000);
      final reversal = (await db.select(db.financialEntries).get()).singleWhere(
        (entry) => entry.reversalOfId == expenseId,
      );
      final originalJournal = (await db.select(db.journalEntries).get())
          .singleWhere((journal) => journal.sourceId == expenseId);
      final reversalJournal = (await db.select(db.journalEntries).get())
          .singleWhere((journal) => journal.sourceId == reversal.id);
      expect(reversalJournal.reversalOfId, originalJournal.id);
      final income = await (db.select(
        db.journalLines,
      )..where((l) => l.accountCode.equals('income'))).get();
      final expense = (await db.select(db.journalLines).get())
          .where((l) => l.accountCode.startsWith('expense:'))
          .toList();
      expect(income, isEmpty);
      expect(
        expense.fold<int>(0, (s, l) => s + l.debitPaisa - l.creditPaisa),
        0,
      );
      expect(await finance.verifyReconciliation(), isTrue);
    },
  );

  test(
    'invalid, overdrawn, and conflicting idempotent postings are rejected',
    () async {
      await expectLater(
        finance.recordCustomerPayment(
          customerId: customerId,
          accountId: cashId,
          method: 'cash',
          amountPaisa: 0,
          idempotencyKey: 'zero',
        ),
        throwsA(isA<FinancialValidationException>()),
      );
      await expectLater(
        finance.recordCustomerPayment(
          customerId: customerId,
          accountId: cashId,
          method: 'bank',
          amountPaisa: 100,
          idempotencyKey: 'wrong-account-method',
        ),
        throwsA(isA<FinancialValidationException>()),
      );
      await expectLater(
        finance.recordExpense(
          accountId: cashId,
          category: 'fuel',
          amountPaisa: 1,
          notes: 'No balance',
          idempotencyKey: 'overdraw',
        ),
        throwsA(isA<FinancialValidationException>()),
      );
      await finance.openAccountBalance(
        accountId: cashId,
        amountPaisa: 1000,
        reason: 'Counted',
        idempotencyKey: 'opening-cash',
      );
      await finance.recordCustomerPayment(
        customerId: customerId,
        accountId: cashId,
        method: 'cash',
        amountPaisa: 100,
        idempotencyKey: 'same-key',
      );
      await expectLater(
        finance.recordCustomerPayment(
          customerId: customerId,
          accountId: cashId,
          method: 'cash',
          amountPaisa: 101,
          idempotencyKey: 'same-key',
        ),
        throwsA(isA<FinancialValidationException>()),
      );
      expect(await finance.verifyReconciliation(), isTrue);
    },
  );

  test(
    'supplier payment allocation spans receipts in chronological order',
    () async {
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: 'stocked-rice',
              name: 'Rice',
              sku: 'RICE-PAY',
              purchasePricePaisa: 5000,
              sellingPricePaisa: 6500,
              baseUnit: 'Bag',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
          );
      final purchases = PurchaseRepository(db);
      for (final invoice in ['SUP-1', 'SUP-2']) {
        await purchases.postReceipt(
          PurchaseReceiptDraft(
            supplierId: supplierId,
            invoiceNumber: invoice,
            freightPaisa: 0,
            cashPaidPaisa: 0,
            lines: const [
              PurchaseLineDraft(
                productId: 'stocked-rice',
                unitName: 'Bag',
                unitFactorMicros: quantityScale,
                quantityMicros: quantityScale,
                ratePaisa: 5000,
              ),
            ],
          ),
          idempotencyKey: invoice,
        );
      }
      await finance.openAccountBalance(
        accountId: cashId,
        amountPaisa: 15000,
        reason: 'Counted cash',
        idempotencyKey: 'cash-opening',
      );
      await finance.recordSupplierPayment(
        supplierId: supplierId,
        accountId: cashId,
        method: 'cash',
        amountPaisa: 7500,
        idempotencyKey: 'pay-two-receipts',
      );
      final entry = (await db.select(db.financialEntries).get()).firstWhere(
        (e) => e.kind == 'supplier_payment',
      );
      final allocations = await (db.select(
        db.paymentAllocations,
      )..where((a) => a.entryId.equals(entry.id))).get();
      expect(allocations, hasLength(2));
      expect(allocations.fold<int>(0, (s, a) => s + a.amountPaisa), 7500);
      expect(await finance.verifyReconciliation(), isTrue);
    },
  );

  test(
    'financial entries and account balance persist in file-backed SQLite',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'saeed-finance-file-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}money.sqlite',
      );
      final fileDb = LocalDatabase(NativeDatabase(file));
      final fileFinance = FinancialRepository(fileDb);
      final account =
          (await fileDb.select(fileDb.financialAccounts).getSingle()).id;
      await fileFinance.openAccountBalance(
        accountId: account,
        amountPaisa: 12000,
        reason: 'Till count',
        idempotencyKey: 'persist-open',
      );
      await fileFinance.recordExpense(
        accountId: account,
        category: 'fuel',
        amountPaisa: 2500,
        notes: 'Delivery fuel',
        idempotencyKey: 'persist-expense',
      );
      await fileDb.close();

      final reopened = LocalDatabase(NativeDatabase(file));
      try {
        final reopenedFinance = FinancialRepository(reopened);
        expect(await reopenedFinance.accountBalance(account), 9500);
        expect(
          await reopened.select(reopened.financialEntries).get(),
          hasLength(2),
        );
        expect(await reopenedFinance.verifyReconciliation(), isTrue);
      } finally {
        await reopened.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'failed posting rolls back the entry, journal, cash and audit together',
    () async {
      await finance.openAccountBalance(
        accountId: cashId,
        amountPaisa: 10000,
        reason: 'Cash count',
        idempotencyKey: 'rollback-open',
      );
      final failing = FinancialRepository(
        db,
        failureInjector: (stage) {
          if (stage == 'afterJournal') throw StateError('Injected failure');
        },
      );
      await expectLater(
        failing.recordExpense(
          accountId: cashId,
          category: 'rent',
          amountPaisa: 2000,
          notes: 'Rollback check',
          idempotencyKey: 'rollback-expense',
        ),
        throwsA(isA<StateError>()),
      );
      expect(await finance.accountBalance(cashId), 10000);
      expect(
        (await db.select(db.financialEntries).get()).where(
          (e) => e.kind == 'expense',
        ),
        isEmpty,
      );
      expect(
        (await db.select(db.journalEntries).get()).where(
          (e) => e.sourceType == 'expense',
        ),
        isEmpty,
      );
      expect(
        (await db.select(db.auditEvents).get()).where(
          (e) => e.entityType == 'expense',
        ),
        isEmpty,
      );
      expect(
        (await db.select(db.idempotencyRecords).get()).where(
          (e) => e.key == 'rollback-expense',
        ),
        isEmpty,
      );
    },
  );
}
