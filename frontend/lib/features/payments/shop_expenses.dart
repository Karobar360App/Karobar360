import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

/// Everyday shop running costs. Every expense is posted to the books at once
/// (expense ledger debit, cash credit) so it lowers Net Profit and Cash-in-Hand.
const shopExpenseCategories = <String>[
  'Rent',
  'Electricity',
  'Tea / Food',
  'Staff',
  'Transport',
  'Other',
];

class ShopExpense {
  const ShopExpense({
    required this.id,
    required this.category,
    required this.amountPaisa,
    required this.notes,
    required this.occurredAt,
  });

  final String id;
  final String category;
  final int amountPaisa;
  final String? notes;
  final DateTime occurredAt;
}

final shopExpensesProvider = StreamProvider<List<ShopExpense>>((ref) {
  ref.keepAlive();
  return ref.watch(shopExpenseRepositoryProvider).watchExpenses();
});

final shopExpenseRepositoryProvider = Provider<ShopExpenseRepository>(
  (ref) => ShopExpenseRepository(ref.watch(localDatabaseProvider)),
);

class ShopExpenseRepository {
  ShopExpenseRepository(this.db);

  final LocalDatabase db;
  static int _counter = 0;

  Stream<List<ShopExpense>> watchExpenses() {
    return (db.select(db.financialEntries)
          ..where(
            (row) =>
                row.kind.isIn(const ['expense', 'shop_expense']) &
                row.category.isNotNull(),
          )
          ..orderBy([(row) => OrderingTerm.desc(row.occurredAt)]))
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              ShopExpense(
                id: row.id,
                category: row.category ?? 'Other',
                amountPaisa: row.amountPaisa,
                notes: row.notes,
                occurredAt: row.occurredAt,
              ),
          ],
        );
  }

  Future<String> record({
    required String category,
    required int amountPaisa,
    required String notes,
    String method = 'cash',
  }) async {
    final label = category.trim().isEmpty ? 'Other' : category.trim();
    if (amountPaisa <= 0) {
      throw const ShopExpenseException('Enter a positive expense amount.');
    }
    final id = _id('shop-expense');
    final journalId = _id('journal');
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await db
          .into(db.journalEntries)
          .insert(
            JournalEntriesCompanion.insert(
              id: journalId,
              sourceType: 'shop_expense',
              sourceId: id,
              reason: Value(notes.trim().isEmpty ? label : notes.trim()),
              occurredAt: now,
            ),
          );
      await db
          .into(db.journalLines)
          .insert(
            JournalLinesCompanion.insert(
              id: _id('jl'),
              journalId: journalId,
              accountCode: 'expense:${label.toLowerCase()}',
              debitPaisa: Value(amountPaisa),
            ),
          );
      await db
          .into(db.journalLines)
          .insert(
            JournalLinesCompanion.insert(
              id: _id('jl'),
              journalId: journalId,
              accountCode: method == 'cash' ? 'cash' : 'digital:$method',
              creditPaisa: Value(amountPaisa),
            ),
          );
      await db
          .into(db.financialEntries)
          .insert(
            FinancialEntriesCompanion.insert(
              id: id,
              kind: 'shop_expense',
              amountPaisa: amountPaisa,
              method: Value(method),
              category: Value(label),
              notes: Value(notes.trim().isEmpty ? null : notes.trim()),
              occurredAt: now,
            ),
          );
    });
    return id;
  }

  static String _id(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
}

class ShopExpenseException implements Exception {
  const ShopExpenseException(this.message);
  final String message;
  @override
  String toString() => message;
}
