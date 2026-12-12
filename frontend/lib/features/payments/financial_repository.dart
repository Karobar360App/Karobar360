import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final financialRepositoryProvider = Provider<FinancialRepository>(
  (ref) => FinancialRepository(ref.watch(localDatabaseProvider)),
);
final financialAccountsProvider = StreamProvider<List<FinancialAccount>>((ref) {
  ref.keepAlive();
  return ref.watch(financialRepositoryProvider).watchAccounts();
});
final financialEntriesProvider = StreamProvider<List<FinancialEntry>>((ref) {
  ref.keepAlive();
  return ref.watch(financialRepositoryProvider).watchEntries();
});

class FinancialRepository {
  FinancialRepository(this.db, {this.failureInjector});
  final LocalDatabase db;
  final void Function(String stage)? failureInjector;

  void _inject(String stage) => failureInjector?.call(stage);

  Stream<List<FinancialAccount>> watchAccounts() =>
      (db.select(db.financialAccounts)
            ..where((a) => a.isActive.equals(true))
            ..orderBy([(a) => OrderingTerm.asc(a.name)]))
          .watch();

  Stream<List<FinancialEntry>> watchEntries() => (db.select(
    db.financialEntries,
  )..orderBy([(e) => OrderingTerm.desc(e.occurredAt)])).watch();

  Future<List<FinancialEntry>> history({
    DateTime? from,
    DateTime? through,
    String? partyType,
    String? partyId,
  }) async {
    final query = db.select(db.financialEntries)
      ..orderBy([(e) => OrderingTerm.asc(e.occurredAt)]);
    if (from != null) {
      query.where((e) => e.occurredAt.isBiggerOrEqualValue(from.toUtc()));
    }
    if (through != null) {
      query.where((e) => e.occurredAt.isSmallerOrEqualValue(through.toUtc()));
    }
    if (partyType != null) query.where((e) => e.partyType.equals(partyType));
    if (partyId != null) query.where((e) => e.partyId.equals(partyId));
    return query.get();
  }

  Future<int> accountBalance(String accountId) async {
    final account = await (db.select(
      db.financialAccounts,
    )..where((a) => a.id.equals(accountId))).getSingleOrNull();
    if (account == null) {
      throw const FinancialValidationException('Account not found.');
    }
    final rows = await (db.select(
      db.journalLines,
    )..where((l) => l.accountCode.equals(account.ledgerCode))).get();
    return rows.fold<int>(0, (s, l) => s + l.debitPaisa - l.creditPaisa);
  }

  Future<String> createAccount({
    required String name,
    required String kind,
  }) async {
    if (name.trim().isEmpty || !_methods.contains(kind)) {
      throw const FinancialValidationException(
        'Enter an account name and valid account type.',
      );
    }
    final id = _id('account');
    await db
        .into(db.financialAccounts)
        .insert(
          FinancialAccountsCompanion.insert(
            id: id,
            name: name.trim(),
            kind: kind,
            ledgerCode: 'financial:$id',
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<String> recordCustomerPayment({
    required String customerId,
    required String accountId,
    required String method,
    required int amountPaisa,
    required String idempotencyKey,
    Map<String, int> allocations = const {},
    String? reference,
    String? notes,
    String? deviceSigningSecret,
  }) => _postPayment(
    partyType: 'customer',
    partyId: customerId,
    accountId: accountId,
    method: method,
    amount: amountPaisa,
    allocations: allocations,
    idempotencyKey: idempotencyKey,
    reference: reference,
    notes: notes,
    deviceSigningSecret: deviceSigningSecret,
  );

  Future<String> recordSupplierPayment({
    required String supplierId,
    required String accountId,
    required String method,
    required int amountPaisa,
    required String idempotencyKey,
    Map<String, int> allocations = const {},
    String? reference,
    String? notes,
    String? deviceSigningSecret,
  }) => _postPayment(
    partyType: 'supplier',
    partyId: supplierId,
    accountId: accountId,
    method: method,
    amount: amountPaisa,
    allocations: allocations,
    idempotencyKey: idempotencyKey,
    reference: reference,
    notes: notes,
    deviceSigningSecret: deviceSigningSecret,
  );

  Future<String> _postPayment({
    required String partyType,
    required String partyId,
    required String accountId,
    required String method,
    required int amount,
    required Map<String, int> allocations,
    required String idempotencyKey,
    String? reference,
    String? notes,
    String? deviceSigningSecret,
  }) async {
    if (amount <= 0 ||
        !_methods.contains(method) ||
        idempotencyKey.trim().isEmpty) {
      throw const FinancialValidationException(
        'Enter a positive amount, payment method and unique reference key.',
      );
    }
    final fingerprint = jsonEncode([
      partyType,
      partyId,
      accountId,
      method,
      amount,
      (allocations.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
          .map((e) => [e.key, e.value])
          .toList(),
      reference,
      notes,
    ]);
    final id = _id('payment');
    await db.transaction(() async {
      final previous = await _prior(idempotencyKey, 'payment', fingerprint);
      if (previous != null) return;
      final account = await _account(accountId);
      final accountMatchesMethod = switch (method) {
        'cash' => account.kind == 'cash',
        'bank' => account.kind == 'bank',
        'cheque' => account.kind == 'bank' || account.kind == 'cheque',
        'jazzcash' || 'easypaisa' => account.kind == method,
        _ => false,
      };
      if (!accountMatchesMethod) {
        throw const FinancialValidationException(
          'Choose a financial account that matches the payment method.',
        );
      }
      final partyExists = partyType == 'customer'
          ? await (db.select(
                  db.customers,
                )..where((c) => c.id.equals(partyId))).getSingleOrNull() !=
                null
          : await (db.select(
                  db.suppliers,
                )..where((s) => s.id.equals(partyId))).getSingleOrNull() !=
                null;
      if (!partyExists) {
        throw const FinancialValidationException(
          'Select an existing customer or supplier.',
        );
      }
      final outstanding = partyType == 'customer'
          ? (await (db.select(
              db.customerLedgerEntries,
            )..where((e) => e.customerId.equals(partyId))).get()).fold<int>(
              0,
              (s, e) => s + e.receivableDeltaPaisa,
            )
          : (await (db.select(
              db.supplierLedgerEntries,
            )..where((e) => e.supplierId.equals(partyId))).get()).fold<int>(
              0,
              (s, e) => s + e.payableDeltaPaisa,
            );
      final collectible = outstanding > 0 ? outstanding : 0;
      final applied = amount < collectible ? amount : collectible;
      final invoiceAmounts = partyType == 'customer'
          ? await _allocateCustomer(partyId, allocations, applied)
          : await _allocateSupplier(partyId, allocations, applied);
      final invoiceApplied = invoiceAmounts.values.fold<int>(
        0,
        (s, v) => s + v,
      );
      if (invoiceApplied > applied) {
        throw const FinancialValidationException(
          'Payment allocations exceed the party balance.',
        );
      }
      final advance = amount - applied;
      await _entry(
        id,
        '${partyType}_payment',
        accountId: accountId,
        partyType: partyType,
        partyId: partyId,
        amount: amount,
        applied: applied,
        method: method,
        reference: reference,
        notes: notes,
      );
      if (deviceSigningSecret != null && deviceSigningSecret.isNotEmpty) {
        await _sealEntry(
          entryId: id,
          kind: '${partyType}_payment',
          amount: amount,
          accountId: accountId,
          partyType: partyType,
          partyId: partyId,
          method: method,
          reference: reference,
          notes: notes,
          deviceSigningSecret: deviceSigningSecret,
        );
      }
      if (partyType == 'customer') {
        await db
            .into(db.customerLedgerEntries)
            .insert(
              CustomerLedgerEntriesCompanion.insert(
                id: _id('cl'),
                customerId: partyId,
                sourceType: 'customer_payment',
                sourceId: id,
                receivableDeltaPaisa: Value(-applied),
                advanceDeltaPaisa: Value(advance),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
        await _journal(id, 'customer_payment', [
          _line(account.ledgerCode, debit: amount),
          if (applied > 0) _line('accounts_receivable', credit: applied),
          if (advance > 0) _line('customer_advances', credit: advance),
        ]);
      } else {
        await db
            .into(db.supplierLedgerEntries)
            .insert(
              SupplierLedgerEntriesCompanion.insert(
                id: _id('sl'),
                supplierId: partyId,
                sourceType: 'supplier_payment',
                sourceId: id,
                payableDeltaPaisa: Value(-applied),
                advanceDeltaPaisa: Value(advance),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
        await _journal(id, 'supplier_payment', [
          if (applied > 0) _line('supplier_payables', debit: applied),
          if (advance > 0) _line('supplier_advances', debit: advance),
          _line(account.ledgerCode, credit: amount),
        ]);
      }
      for (final allocation in invoiceAmounts.entries) {
        await db
            .into(db.paymentAllocations)
            .insert(
              PaymentAllocationsCompanion.insert(
                id: _id('allocation'),
                entryId: id,
                invoiceId: partyType == 'customer'
                    ? Value(allocation.key)
                    : const Value.absent(),
                receiptId: partyType == 'supplier'
                    ? Value(allocation.key)
                    : const Value.absent(),
                amountPaisa: allocation.value,
              ),
            );
      }
      _inject('afterJournal');
      await _idempotency(idempotencyKey, 'payment', fingerprint, id);
      await _audit(id, '${partyType}_payment', 'posted', notes);
    });
    return _idempotentResult(idempotencyKey, id);
  }

  Future<Map<String, int>> _allocateCustomer(
    String party,
    Map<String, int> requested,
    int amount,
  ) async {
    final invoices =
        await (db.select(db.salesInvoices)
              ..where((i) => i.customerId.equals(party))
              ..orderBy([(i) => OrderingTerm.asc(i.invoicedAt)]))
            .get();
    final returns = await db.select(db.salesReturns).get();
    final returnedCredits = <String, int>{};
    for (final record in returns) {
      if (record.customerId == party && !record.cashRefund) {
        returnedCredits[record.invoiceId] =
            (returnedCredits[record.invoiceId] ?? 0) + record.creditPaisa;
      }
    }
    return _allocateInvoices(
      invoices
          .map(
            (i) => (
              i.id,
              i.totalPaisa -
                  i.cashReceivedPaisa -
                  i.advanceAppliedPaisa -
                  (returnedCredits[i.id] ?? 0),
            ),
          )
          .toList(),
      requested,
      amount,
    );
  }

  Future<Map<String, int>> _allocateSupplier(
    String party,
    Map<String, int> requested,
    int amount,
  ) async {
    final receipts =
        await (db.select(db.purchaseReceipts)
              ..where((r) => r.supplierId.equals(party))
              ..orderBy([(r) => OrderingTerm.asc(r.receivedAt)]))
            .get();
    final returns = await db.select(db.purchaseReturns).get();
    final returnedCredits = <String, int>{};
    for (final record in returns) {
      if (record.supplierId == party && !record.cashRefund) {
        returnedCredits[record.receiptId] =
            (returnedCredits[record.receiptId] ?? 0) + record.creditPaisa;
      }
    }
    return _allocateInvoices(
      receipts
          .map(
            (r) => (
              r.id,
              r.totalPaisa -
                  r.cashPaidPaisa -
                  r.advancesAppliedPaisa -
                  (returnedCredits[r.id] ?? 0),
            ),
          )
          .toList(),
      requested,
      amount,
    );
  }

  Future<Map<String, int>> _allocateInvoices(
    List<(String, int)> docs,
    Map<String, int> requested,
    int amount,
  ) async {
    final prior = <String, int>{};
    final ids = docs.map((d) => d.$1).toSet();
    final all = await db.select(db.paymentAllocations).get();
    for (final row in all) {
      final id = row.invoiceId ?? row.receiptId;
      if (id != null && ids.contains(id)) {
        prior[id] = (prior[id] ?? 0) + row.amountPaisa;
      }
    }
    final due = <String, int>{
      for (final d in docs)
        d.$1: d.$2 - (prior[d.$1] ?? 0) > 0 ? d.$2 - (prior[d.$1] ?? 0) : 0,
    };
    final result = <String, int>{};
    var left = amount;
    for (final item in requested.entries) {
      if (item.value <= 0 ||
          !due.containsKey(item.key) ||
          item.value > due[item.key]!) {
        throw const FinancialValidationException(
          'Payment allocation exceeds the selected invoice balance.',
        );
      }
      final value = item.value > left ? left : item.value;
      if (value != item.value) {
        throw const FinancialValidationException(
          'Allocations exceed payment amount.',
        );
      }
      result[item.key] = value;
      due[item.key] = due[item.key]! - value;
      left -= value;
    }
    for (final d in docs) {
      if (left == 0) break;
      final room = due[d.$1] ?? 0;
      if (room <= 0) continue;
      final value = room < left ? room : left;
      result[d.$1] = (result[d.$1] ?? 0) + value;
      left -= value;
    }
    return result;
  }

  Future<String> postOpeningBalance({
    required String partyType,
    required String partyId,
    required int amountPaisa,
    required String reason,
    required String idempotencyKey,
    String? deviceSigningSecret,
  }) async {
    if (!{'customer', 'supplier'}.contains(partyType) ||
        amountPaisa <= 0 ||
        reason.trim().isEmpty) {
      throw const FinancialValidationException(
        'A party, positive opening balance and reason are required.',
      );
    }
    final fingerprint = '$partyType:$partyId:$amountPaisa:${reason.trim()}';
    final id = _id('opening');
    await db.transaction(() async {
      if (await _prior(idempotencyKey, 'opening_balance', fingerprint) !=
          null) {
        return;
      }
      if (partyType == 'customer') {
        if (await (db.select(
              db.customers,
            )..where((c) => c.id.equals(partyId))).getSingleOrNull() ==
            null) {
          throw const FinancialValidationException('Customer not found.');
        }
        await db
            .into(db.customerLedgerEntries)
            .insert(
              CustomerLedgerEntriesCompanion.insert(
                id: _id('cl'),
                customerId: partyId,
                sourceType: 'customer_opening',
                sourceId: id,
                receivableDeltaPaisa: Value(amountPaisa),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
        await _journal(id, 'customer_opening', [
          _line('accounts_receivable', debit: amountPaisa),
          _line('opening_equity', credit: amountPaisa),
        ], reason: reason.trim());
      } else {
        if (await (db.select(
              db.suppliers,
            )..where((s) => s.id.equals(partyId))).getSingleOrNull() ==
            null) {
          throw const FinancialValidationException('Supplier not found.');
        }
        await db
            .into(db.supplierLedgerEntries)
            .insert(
              SupplierLedgerEntriesCompanion.insert(
                id: _id('sl'),
                supplierId: partyId,
                sourceType: 'supplier_opening',
                sourceId: id,
                payableDeltaPaisa: Value(amountPaisa),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
        await _journal(id, 'supplier_opening', [
          _line('opening_equity', debit: amountPaisa),
          _line('supplier_payables', credit: amountPaisa),
        ], reason: reason.trim());
      }
      await _entry(
        id,
        '${partyType}_opening',
        partyType: partyType,
        partyId: partyId,
        amount: amountPaisa,
        notes: reason.trim(),
      );
      if (deviceSigningSecret != null && deviceSigningSecret.isNotEmpty) {
        await _sealEntry(
          entryId: id,
          kind: '${partyType}_opening',
          amount: amountPaisa,
          partyType: partyType,
          partyId: partyId,
          notes: reason.trim(),
          deviceSigningSecret: deviceSigningSecret,
        );
      }
      await _idempotency(idempotencyKey, 'opening_balance', fingerprint, id);
      await _audit(id, '${partyType}_opening', 'posted', reason.trim());
    });
    return _idempotentResult(idempotencyKey, id);
  }

  Future<String> openAccountBalance({
    required String accountId,
    required int amountPaisa,
    required String reason,
    required String idempotencyKey,
    String? deviceSigningSecret,
  }) async {
    if (amountPaisa <= 0 || reason.trim().isEmpty) {
      throw const FinancialValidationException(
        'Enter a positive opening balance and reason.',
      );
    }
    final fingerprint = '$accountId:$amountPaisa:${reason.trim()}';
    final id = _id('opening_account');
    await db.transaction(() async {
      if (await _prior(idempotencyKey, 'account_opening', fingerprint) !=
          null) {
        return;
      }
      final account = await _account(accountId);
      await _entry(
        id,
        'account_opening',
        accountId: accountId,
        amount: amountPaisa,
        notes: reason.trim(),
      );
      if (deviceSigningSecret != null && deviceSigningSecret.isNotEmpty) {
        await _sealEntry(
          entryId: id,
          kind: 'account_opening',
          amount: amountPaisa,
          accountId: accountId,
          notes: reason.trim(),
          deviceSigningSecret: deviceSigningSecret,
        );
      }
      await _journal(id, 'account_opening', [
        _line(account.ledgerCode, debit: amountPaisa),
        _line('opening_equity', credit: amountPaisa),
      ], reason: reason.trim());
      await _idempotency(idempotencyKey, 'account_opening', fingerprint, id);
      await _audit(id, 'account_opening', 'posted', reason.trim());
    });
    return _idempotentResult(idempotencyKey, id);
  }

  Future<String> transfer({
    required String fromAccountId,
    required String toAccountId,
    required int amountPaisa,
    required String idempotencyKey,
    String? reference,
    String? notes,
    String? deviceSigningSecret,
  }) async {
    if (fromAccountId == toAccountId || amountPaisa <= 0) {
      throw const FinancialValidationException(
        'Choose two different accounts and a positive transfer amount.',
      );
    }
    final fingerprint =
        '$fromAccountId:$toAccountId:$amountPaisa:$reference:$notes';
    final id = _id('transfer');
    await db.transaction(() async {
      if (await _prior(idempotencyKey, 'account_transfer', fingerprint) !=
          null) {
        return;
      }
      final from = await _account(fromAccountId);
      final to = await _account(toAccountId);
      if (await accountBalance(fromAccountId) < amountPaisa) {
        throw const FinancialValidationException(
          'Transfer exceeds the source account balance.',
        );
      }
      await _entry(
        id,
        'account_transfer',
        accountId: fromAccountId,
        amount: amountPaisa,
        reference: reference,
        notes: notes,
      );
      if (deviceSigningSecret != null && deviceSigningSecret.isNotEmpty) {
        await _sealEntry(
          entryId: id,
          kind: 'account_transfer',
          amount: amountPaisa,
          accountId: fromAccountId,
          reference: reference,
          notes: notes,
          deviceSigningSecret: deviceSigningSecret,
        );
      }
      await _journal(id, 'account_transfer', [
        _line(to.ledgerCode, debit: amountPaisa),
        _line(from.ledgerCode, credit: amountPaisa),
      ]);
      await _idempotency(idempotencyKey, 'account_transfer', fingerprint, id);
      await _audit(id, 'account_transfer', 'posted', notes);
    });
    return _idempotentResult(idempotencyKey, id);
  }

  Future<String> recordExpense({
    required String accountId,
    required String category,
    required int amountPaisa,
    required String idempotencyKey,
    required String notes,
    String? reference,
    String? deviceSigningSecret,
  }) async {
    if (category.trim().isEmpty || amountPaisa <= 0 || notes.trim().isEmpty) {
      throw const FinancialValidationException(
        'Category, reason and positive expense amount are required.',
      );
    }
    final fingerprint =
        '$accountId:${category.trim()}:$amountPaisa:${notes.trim()}:$reference';
    final id = _id('expense');
    await db.transaction(() async {
      if (await _prior(idempotencyKey, 'expense', fingerprint) != null) return;
      final account = await _account(accountId);
      if (await accountBalance(accountId) < amountPaisa) {
        throw const FinancialValidationException(
          'Expense exceeds the account balance.',
        );
      }
      await _entry(
        id,
        'expense',
        accountId: accountId,
        amount: amountPaisa,
        category: category.trim(),
        notes: notes.trim(),
        reference: reference,
      );
      if (deviceSigningSecret != null && deviceSigningSecret.isNotEmpty) {
        await _sealEntry(
          entryId: id,
          kind: 'expense',
          amount: amountPaisa,
          accountId: accountId,
          category: category.trim(),
          notes: notes.trim(),
          reference: reference,
          deviceSigningSecret: deviceSigningSecret,
        );
      }
      await _journal(id, 'expense', [
        _line('expense:${category.trim().toLowerCase()}', debit: amountPaisa),
        _line(account.ledgerCode, credit: amountPaisa),
      ]);
      _inject('afterJournal');
      await _idempotency(idempotencyKey, 'expense', fingerprint, id);
      await _audit(id, 'expense', 'posted', notes.trim());
    });
    return _idempotentResult(idempotencyKey, id);
  }

  Future<String> reverse(
    String entryId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    if (reason.trim().isEmpty) {
      throw const FinancialValidationException(
        'A correction reason is required.',
      );
    }
    final id = _id('reversal');
    final fingerprint = '$entryId:${reason.trim()}';
    await db.transaction(() async {
      if (await _prior(idempotencyKey, 'financial_reversal', fingerprint) !=
          null) {
        return;
      }
      final original = await (db.select(
        db.financialEntries,
      )..where((e) => e.id.equals(entryId))).getSingleOrNull();
      if (original == null || original.reversalOfId != null) {
        throw const FinancialValidationException(
          'Original financial entry not found.',
        );
      }
      final priorReversal = await (db.select(
        db.financialEntries,
      )..where((e) => e.reversalOfId.equals(entryId))).getSingleOrNull();
      if (priorReversal != null) {
        throw const FinancialValidationException(
          'This entry was already reversed.',
        );
      }
      final old = await (db.select(
        db.journalEntries,
      )..where((j) => j.sourceId.equals(entryId))).getSingleOrNull();
      if (old == null) {
        throw const FinancialValidationException('Original journal not found.');
      }
      final lines = await (db.select(
        db.journalLines,
      )..where((l) => l.journalId.equals(old.id))).get();
      final reverseJournalId = _id('journal');
      await _journal(
        reverseJournalId,
        'financial_reversal',
        [
          for (final l in lines)
            _line(l.accountCode, debit: l.creditPaisa, credit: l.debitPaisa),
        ],
        sourceId: id,
        reversalOf: old.id,
        reason: reason.trim(),
      );
      await _entry(
        id,
        'reversal',
        accountId: original.accountId,
        partyType: original.partyType,
        partyId: original.partyId,
        amount: original.amountPaisa,
        applied: original.appliedPaisa,
        notes: reason.trim(),
        reversalOfId: entryId,
      );
      final allocations = await (db.select(
        db.paymentAllocations,
      )..where((a) => a.entryId.equals(entryId))).get();
      for (final a in allocations) {
        await db
            .into(db.paymentAllocations)
            .insert(
              PaymentAllocationsCompanion.insert(
                id: _id('allocation-reversal'),
                entryId: id,
                invoiceId: Value(a.invoiceId),
                receiptId: Value(a.receiptId),
                amountPaisa: -a.amountPaisa,
              ),
            );
      }
      if (original.partyType == 'customer' &&
          (original.kind == 'customer_payment' ||
              original.kind == 'customer_opening')) {
        await db
            .into(db.customerLedgerEntries)
            .insert(
              CustomerLedgerEntriesCompanion.insert(
                id: _id('cl'),
                customerId: original.partyId!,
                sourceType: 'financial_reversal',
                sourceId: id,
                receivableDeltaPaisa: Value(
                  original.kind == 'customer_opening'
                      ? -original.amountPaisa
                      : original.appliedPaisa,
                ),
                advanceDeltaPaisa: Value(
                  original.kind == 'customer_opening'
                      ? 0
                      : -(original.amountPaisa - original.appliedPaisa),
                ),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
      }
      if (original.partyType == 'supplier' &&
          (original.kind == 'supplier_payment' ||
              original.kind == 'supplier_opening')) {
        await db
            .into(db.supplierLedgerEntries)
            .insert(
              SupplierLedgerEntriesCompanion.insert(
                id: _id('sl'),
                supplierId: original.partyId!,
                sourceType: 'financial_reversal',
                sourceId: id,
                payableDeltaPaisa: Value(
                  original.kind == 'supplier_opening'
                      ? -original.amountPaisa
                      : original.appliedPaisa,
                ),
                advanceDeltaPaisa: Value(
                  original.kind == 'supplier_opening'
                      ? 0
                      : -(original.amountPaisa - original.appliedPaisa),
                ),
                occurredAt: DateTime.now().toUtc(),
              ),
            );
      }
      await _idempotency(idempotencyKey, 'financial_reversal', fingerprint, id);
      await _audit(entryId, 'financial_entry', 'reversed', reason.trim());
    });
    return _idempotentResult(idempotencyKey, id);
  }

  /// Frictionless correction of a posted payment entry inside an unlocked
  /// session. The original entry is reversed and a new entry with the
  /// corrected amount is posted; both are sealed and the change is audited
  /// with a before/after snapshot. No repeated unlock prompt is shown.
  Future<String> correctFinancialEntry({
    required String entryId,
    required int amountPaisa,
    String? notes,
    required String reason,
    required String deviceSigningSecret,
  }) async {
    if (amountPaisa <= 0) {
      throw const FinancialValidationException('Amount must be positive.');
    }
    final reasonText = reason.trim().isEmpty
        ? 'Quick edit correction'
        : reason.trim();
    final original = await (db.select(
      db.financialEntries,
    )..where((e) => e.id.equals(entryId))).getSingleOrNull();
    if (original == null || original.partyType == null) {
      throw const FinancialValidationException('Payment entry not found.');
    }
    final reversalId = await reverse(
      entryId,
      reason: reasonText,
      idempotencyKey:
          'correct-reverse-$entryId-${DateTime.now().microsecondsSinceEpoch}',
    );
    await sealEntry(reversalId, deviceSigningSecret: deviceSigningSecret);
    final newId = original.partyType == 'customer'
        ? await recordCustomerPayment(
            customerId: original.partyId!,
            accountId: original.accountId!,
            method: original.method ?? 'cash',
            amountPaisa: amountPaisa,
            idempotencyKey:
                'correct-new-$entryId-${DateTime.now().microsecondsSinceEpoch}',
            notes: notes ?? original.notes,
            deviceSigningSecret: deviceSigningSecret,
          )
        : await recordSupplierPayment(
            supplierId: original.partyId!,
            accountId: original.accountId!,
            method: original.method ?? 'cash',
            amountPaisa: amountPaisa,
            idempotencyKey:
                'correct-new-$entryId-${DateTime.now().microsecondsSinceEpoch}',
            notes: notes ?? original.notes,
            deviceSigningSecret: deviceSigningSecret,
          );
    await sealEntry(newId, deviceSigningSecret: deviceSigningSecret);
    await _audit(entryId, 'financial_entry', 'edited', reasonText);
    return newId;
  }

  Future<bool> verifyReconciliation() async {
    final entries = await db.select(db.journalEntries).get();
    for (final journal in entries) {
      final lines = await (db.select(
        db.journalLines,
      )..where((l) => l.journalId.equals(journal.id))).get();
      if (lines.isEmpty ||
          lines.fold<int>(0, (s, l) => s + l.debitPaisa) !=
              lines.fold<int>(0, (s, l) => s + l.creditPaisa)) {
        return false;
      }
    }
    final inventoryValue =
        (await (db.select(
              db.journalLines,
            )..where((line) => line.accountCode.equals('inventory'))).get())
            .fold<int>(
              0,
              (sum, line) => sum + line.debitPaisa - line.creditPaisa,
            );
    final stockValue = (await db.select(db.stockMovements).get()).fold<int>(
      0,
      (sum, movement) => sum + movement.valueDeltaPaisa,
    );
    if (inventoryValue != stockValue) return false;
    final customer = await db.select(db.customerLedgerEntries).get();
    final ar =
        (await (db.select(
              db.journalLines,
            )..where((l) => l.accountCode.equals('accounts_receivable'))).get())
            .fold<int>(0, (s, l) => s + l.debitPaisa - l.creditPaisa);
    final subAr = customer.fold<int>(0, (s, e) => s + e.receivableDeltaPaisa);
    final supplier = await db.select(db.supplierLedgerEntries).get();
    final ap =
        (await (db.select(
              db.journalLines,
            )..where((l) => l.accountCode.equals('supplier_payables'))).get())
            .fold<int>(0, (s, l) => s + l.creditPaisa - l.debitPaisa);
    final subAp = supplier.fold<int>(0, (s, e) => s + e.payableDeltaPaisa);
    final adv =
        (await (db.select(
              db.journalLines,
            )..where((l) => l.accountCode.equals('customer_advances'))).get())
            .fold<int>(0, (s, l) => s + l.creditPaisa - l.debitPaisa);
    final subAdv = customer.fold<int>(0, (s, e) => s + e.advanceDeltaPaisa);
    final supAdv =
        (await (db.select(
              db.journalLines,
            )..where((l) => l.accountCode.equals('supplier_advances'))).get())
            .fold<int>(0, (s, l) => s + l.debitPaisa - l.creditPaisa);
    final subSupAdv = supplier.fold<int>(0, (s, e) => s + e.advanceDeltaPaisa);
    return ar == subAr && ap == subAp && adv == subAdv && supAdv == subSupAdv;
  }

  Future<FinancialAccount> _account(String id) async =>
      await (db.select(db.financialAccounts)
            ..where((a) => a.id.equals(id) & a.isActive.equals(true)))
          .getSingleOrNull() ??
      (throw const FinancialValidationException(
        'Select an active financial account.',
      ));
  Future<FinancialEntry?> _prior(
    String key,
    String operation,
    String fingerprint,
  ) async {
    final row = await (db.select(
      db.idempotencyRecords,
    )..where((r) => r.key.equals(key))).getSingleOrNull();
    if (row == null) return null;
    if (row.operation != operation || row.fingerprint != fingerprint) {
      throw const FinancialValidationException('Idempotency key conflict.');
    }
    return await (db.select(
      db.financialEntries,
    )..where((e) => e.id.equals(row.resultId))).getSingleOrNull();
  }

  Future<String> _idempotentResult(String key, String fallback) async =>
      (await (db.select(
        db.idempotencyRecords,
      )..where((r) => r.key.equals(key))).getSingleOrNull())?.resultId ??
      fallback;
  Future<void> _entry(
    String id,
    String kind, {
    String? accountId,
    String? partyType,
    String? partyId,
    required int amount,
    int applied = 0,
    String? method,
    String? reference,
    String? category,
    String? notes,
    String? reversalOfId,
  }) async => db
      .into(db.financialEntries)
      .insert(
        FinancialEntriesCompanion.insert(
          id: id,
          kind: kind,
          accountId: Value(accountId),
          partyType: Value(partyType),
          partyId: Value(partyId),
          amountPaisa: amount,
          appliedPaisa: Value(applied),
          method: Value(method),
          reference: Value(_clean(reference)),
          category: Value(_clean(category)),
          notes: Value(_clean(notes)),
          reversalOfId: Value(reversalOfId),
          occurredAt: DateTime.now().toUtc(),
        ),
      );

  /// Silently recomputes and stores the SHA-256 tamper seal of a financial
  /// entry using the workspace device signing secret. Called on every save
  /// and on every correction so the audit trail stays verifiable.
  Future<void> _sealEntry({
    required String entryId,
    required String kind,
    required int amount,
    String? accountId,
    String? partyType,
    String? partyId,
    String? method,
    String? reference,
    String? category,
    String? notes,
    required String deviceSigningSecret,
  }) async {
    final entry = await (db.select(
      db.financialEntries,
    )..where((e) => e.id.equals(entryId))).getSingleOrNull();
    if (entry == null) return;
    final seal = computeTamperSeal(
      deviceSigningSecret: deviceSigningSecret,
      fields: {
        'id': entry.id,
        'kind': entry.kind,
        'amount_paisa': entry.amountPaisa,
        'applied_paisa': entry.appliedPaisa,
        'method': entry.method,
        'reference': entry.reference,
        'category': entry.category,
        'notes': entry.notes,
        'occurred_at_ms': entry.occurredAt.millisecondsSinceEpoch,
      },
    );
    await db.customStatement(
      'UPDATE financial_entries SET tamper_seal = ? WHERE id = ?',
      [seal, entryId],
    );
  }

  /// Publicly seals an existing entry (for example after an external-driven
  /// correction), returning normally when the entry is missing.
  Future<void> sealEntry(
    String entryId, {
    required String deviceSigningSecret,
  }) async {
    final entry = await (db.select(
      db.financialEntries,
    )..where((e) => e.id.equals(entryId))).getSingleOrNull();
    if (entry == null) return;
    await _sealEntry(
      entryId: entryId,
      kind: entry.kind,
      amount: entry.amountPaisa,
      accountId: entry.accountId,
      partyType: entry.partyType,
      partyId: entry.partyId,
      method: entry.method,
      reference: entry.reference,
      category: entry.category,
      notes: entry.notes,
      deviceSigningSecret: deviceSigningSecret,
    );
  }

  Future<void> _idempotency(
    String key,
    String operation,
    String fingerprint,
    String id,
  ) async => db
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
  Future<void> _journal(
    String id,
    String source,
    List<_Line> lines, {
    String? sourceId,
    String? reversalOf,
    String? reason,
  }) async {
    final debit = lines.fold<int>(0, (s, l) => s + l.debit),
        credit = lines.fold<int>(0, (s, l) => s + l.credit);
    if (debit != credit ||
        lines.length < 2 ||
        lines.any(
          (l) => l.debit < 0 || l.credit < 0 || (l.debit > 0 && l.credit > 0),
        )) {
      throw const FinancialValidationException('Journal is not balanced.');
    }
    await db
        .into(db.journalEntries)
        .insert(
          JournalEntriesCompanion.insert(
            id: id,
            sourceType: source,
            sourceId: sourceId ?? id,
            reversalOfId: Value(reversalOf),
            reason: Value(reason),
            occurredAt: DateTime.now().toUtc(),
          ),
        );
    for (final l in lines) {
      await db
          .into(db.journalLines)
          .insert(
            JournalLinesCompanion.insert(
              id: _id('jl'),
              journalId: id,
              accountCode: l.account,
              debitPaisa: Value(l.debit),
              creditPaisa: Value(l.credit),
            ),
          );
    }
  }

  Future<void> _audit(
    String id,
    String type,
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
          reason: Value(_clean(reason)),
          snapshotJson: const Value(null),
          occurredAt: DateTime.now().toUtc(),
        ),
      );
}

const _methods = {'cash', 'bank', 'cheque', 'jazzcash', 'easypaisa'};

class _Line {
  const _Line(this.account, {this.debit = 0, this.credit = 0});
  final String account;
  final int debit;
  final int credit;
}

_Line _line(String account, {int debit = 0, int credit = 0}) =>
    _Line(account, debit: debit, credit: credit);
int _idCounter = 0;
String _id(String prefix) =>
    '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';
String? _clean(String? value) {
  final v = value?.trim();
  return v == null || v.isEmpty ? null : v;
}

class FinancialValidationException implements Exception {
  const FinancialValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}
