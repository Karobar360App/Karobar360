import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

/// A product the shop should restock soon, judged from local sales history.
class RestockAlert {
  const RestockAlert({
    required this.product,
    required this.stockMicros,
    required this.dailySpeedMicros,
    required this.daysLeft,
  });

  final Product product;
  final int stockMicros;
  final int dailySpeedMicros;
  final double daysLeft;
}

/// Gross margin minus shop expenses for today and the current month.
class NetProfit {
  const NetProfit({
    required this.todayPaisa,
    required this.monthPaisa,
    required this.expensesTodayPaisa,
    required this.expensesMonthPaisa,
  });

  final int todayPaisa;
  final int monthPaisa;
  final int expensesTodayPaisa;
  final int expensesMonthPaisa;
}

class StockInsightsData {
  const StockInsightsData({
    required this.runOut,
    required this.deadStock,
    required this.profit,
    this.expiring = const [],
  });

  final List<RestockAlert> runOut;
  final List<RestockAlert> deadStock;
  final NetProfit profit;

  /// Active stock with an expiry date inside the next 30 days (or past).
  final List<RestockAlert> expiring;

  static const empty = StockInsightsData(
    runOut: [],
    deadStock: [],
    expiring: [],
    profit: NetProfit(
      todayPaisa: 0,
      monthPaisa: 0,
      expensesTodayPaisa: 0,
      expensesMonthPaisa: 0,
    ),
  );
}

final stockInsightsProvider = StreamProvider<StockInsightsData>((ref) {
  ref.keepAlive();
  final db = ref.watch(localDatabaseProvider);
  // Any change in these tables re-runs the local calculation.
  return db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          db.products,
          db.stockMovements,
          db.salesInvoices,
          db.salesInvoiceItems,
          db.financialEntries,
        },
      )
      .watch()
      .asyncMap((_) => StockInsightsRepository(db).compute());
});

class StockInsightsRepository {
  StockInsightsRepository(this.db);

  final LocalDatabase db;

  static const runOutWindowDays = 14;
  static const runOutDaysLimit = 5;
  static const deadStockDays = 45;

  Future<StockInsightsData> compute() async {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(now.year, now.month);
    final salesCutoff14 = todayStart.subtract(
      const Duration(days: runOutWindowDays - 1),
    );
    final salesCutoff45 = todayStart.subtract(
      const Duration(days: deadStockDays),
    );

    final products = await db.select(db.products).get();
    final movements = await db.select(db.stockMovements).get();

    final stock = <String, int>{};
    final sold14 = <String, int>{};
    final sold45 = <String, int>{};
    for (final movement in movements) {
      stock.update(
        movement.productId,
        (value) => value + movement.quantityDeltaMicros,
        ifAbsent: () => movement.quantityDeltaMicros,
      );
      if (movement.sourceType != 'sales_delivery' ||
          movement.quantityDeltaMicros >= 0) {
        continue;
      }
      final sold = -movement.quantityDeltaMicros;
      final at = movement.occurredAt.toLocal();
      if (!at.isBefore(salesCutoff45)) {
        sold45.update(
          movement.productId,
          (value) => value + sold,
          ifAbsent: () => sold,
        );
      }
      if (!at.isBefore(salesCutoff14)) {
        sold14.update(
          movement.productId,
          (value) => value + sold,
          ifAbsent: () => sold,
        );
      }
    }

    final runOut = <RestockAlert>[];
    final deadStock = <RestockAlert>[];
    final expiring = <RestockAlert>[];
    for (final product in products) {
      if (!product.isActive || product.isService) continue;
      final remaining = stock[product.id] ?? 0;
      if (remaining <= 0) continue;
      final expiry = product.expiryDate;
      if (expiry != null) {
        final daysLeft =
            DateTime(expiry.year, expiry.month, expiry.day)
                .difference(todayStart)
                .inDays;
        if (daysLeft <= 30) {
          expiring.add(
            RestockAlert(
              product: product,
              stockMicros: remaining,
              dailySpeedMicros: 0,
              daysLeft: daysLeft.toDouble(),
            ),
          );
        }
      }
      final speed = (sold14[product.id] ?? 0) ~/ runOutWindowDays;
      if (speed > 0) {
        final daysLeft = remaining / speed;
        if (daysLeft <= runOutDaysLimit) {
          runOut.add(
            RestockAlert(
              product: product,
              stockMicros: remaining,
              dailySpeedMicros: speed,
              daysLeft: daysLeft,
            ),
          );
        }
      }
      if ((sold45[product.id] ?? 0) == 0 &&
          product.createdAt.isBefore(salesCutoff45)) {
        deadStock.add(
          RestockAlert(
            product: product,
            stockMicros: remaining,
            dailySpeedMicros: 0,
            daysLeft: 0,
          ),
        );
      }
    }
    runOut.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    deadStock.sort((a, b) => b.stockMicros.compareTo(a.stockMicros));
    expiring.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));

    final invoices =
        await (db.select(db.salesInvoices)..where(
              (row) => row.invoicedAt.isBiggerOrEqualValue(monthStart),
            ))
            .get();
    final invoiceIds = [for (final invoice in invoices) invoice.id];
    final items = invoiceIds.isEmpty
        ? const <SalesInvoiceItem>[]
        : await (db.select(
            db.salesInvoiceItems,
          )..where((row) => row.invoiceId.isIn(invoiceIds))).get();

    final marginByInvoice = <String, int>{};
    for (final item in items) {
      final net =
          ((BigInt.from(item.quantityMicros) * BigInt.from(item.ratePaisa) +
                      BigInt.from(quantityScale ~/ 2)) ~/
                  BigInt.from(quantityScale))
              .toInt() -
          item.discountPaisa;
      marginByInvoice.update(
        item.invoiceId,
        (value) => value + net - item.costSnapshotPaisa,
        ifAbsent: () => net - item.costSnapshotPaisa,
      );
    }
    var marginToday = 0;
    var marginMonth = 0;
    for (final invoice in invoices) {
      final margin = marginByInvoice[invoice.id] ?? 0;
      marginMonth += margin;
      if (!invoice.invoicedAt.toLocal().isBefore(todayStart)) {
        marginToday += margin;
      }
    }

    final entries =
        await (db.select(db.financialEntries)..where(
              (row) =>
                  row.occurredAt.isBiggerOrEqualValue(monthStart) &
                  row.kind.isIn(const ['expense', 'shop_expense', 'reversal']),
            ))
            .get();
    final reversed = {
      for (final entry in entries)
        if (entry.reversalOfId != null) entry.reversalOfId!,
    };
    var expensesToday = 0;
    var expensesMonth = 0;
    for (final entry in entries) {
      if (entry.reversalOfId != null || reversed.contains(entry.id)) continue;
      if (entry.kind != 'expense' && entry.kind != 'shop_expense') continue;
      expensesMonth += entry.amountPaisa;
      if (!entry.occurredAt.toLocal().isBefore(todayStart)) {
        expensesToday += entry.amountPaisa;
      }
    }

    return StockInsightsData(
      runOut: runOut,
      deadStock: deadStock,
      expiring: expiring,
      profit: NetProfit(
        todayPaisa: marginToday - expensesToday,
        monthPaisa: marginMonth - expensesMonth,
        expensesTodayPaisa: expensesToday,
        expensesMonthPaisa: expensesMonth,
      ),
    );
  }
}
