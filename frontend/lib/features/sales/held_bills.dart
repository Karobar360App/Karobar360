import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

/// One line of a parked (held) POS bill.
class HeldBillLine {
  const HeldBillLine({
    required this.productId,
    required this.name,
    this.category,
    required this.unitName,
    required this.ratePaisa,
    required this.quantityMicros,
    this.custom = false,
    this.serial,
  });

  final String productId;
  final String name;
  final String? category;
  final String unitName;
  final int ratePaisa;
  final int quantityMicros;
  final bool custom;
  final String? serial;

  Map<String, Object?> toJson() => {
    'productId': productId,
    'name': name,
    'category': category,
    'unitName': unitName,
    'ratePaisa': ratePaisa,
    'quantityMicros': quantityMicros,
    'custom': custom,
    'serial': serial,
  };

  factory HeldBillLine.fromJson(Map<String, dynamic> json) => HeldBillLine(
    productId: json['productId'] as String,
    name: json['name'] as String,
    category: json['category'] as String?,
    unitName: json['unitName'] as String,
    ratePaisa: json['ratePaisa'] as int,
    quantityMicros: json['quantityMicros'] as int,
    custom: json['custom'] as bool? ?? false,
    serial: json['serial'] as String?,
  );
}

/// A paused customer cart kept on the local SQLite file so the shopkeeper can
/// serve the next customer and resume the parked bill later, even after a
/// restart.
class HeldBill {
  const HeldBill({
    required this.id,
    required this.heldAt,
    required this.lines,
    this.customerId,
    this.credit = false,
    this.discountPaisa = 0,
    this.label = '',
  });

  final String id;
  final DateTime heldAt;
  final List<HeldBillLine> lines;
  final String? customerId;
  final bool credit;
  final int discountPaisa;
  final String label;

  int get itemCount => lines.length;

  int get totalPaisa => lines.fold<int>(0, (sum, line) {
    final gross =
        (BigInt.from(line.quantityMicros) * BigInt.from(line.ratePaisa) +
                BigInt.from(quantityScale ~/ 2)) ~/
            BigInt.from(quantityScale);
    return sum + gross.toInt();
  });

  Map<String, Object?> toJson() => {
    'id': id,
    'heldAt': heldAt.toIso8601String(),
    'lines': [for (final line in lines) line.toJson()],
    'customerId': customerId,
    'credit': credit,
    'discountPaisa': discountPaisa,
    'label': label,
  };

  factory HeldBill.fromJson(Map<String, dynamic> json) => HeldBill(
    id: json['id'] as String,
    heldAt: DateTime.parse(json['heldAt'] as String),
    lines: [
      for (final line in (json['lines'] as List<dynamic>))
        HeldBillLine.fromJson(line as Map<String, dynamic>),
    ],
    customerId: json['customerId'] as String?,
    credit: json['credit'] as bool? ?? false,
    discountPaisa: json['discountPaisa'] as int? ?? 0,
    label: json['label'] as String? ?? '',
  );
}

/// Bumped after every hold / resume / delete so the pill count refreshes.
final heldBillsRevisionProvider = NotifierProvider<HeldBillsRevision, int>(
  HeldBillsRevision.new,
);

class HeldBillsRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final heldBillsProvider = FutureProvider<List<HeldBill>>((ref) {
  ref.watch(heldBillsRevisionProvider);
  return HeldBillRepository(ref.watch(localDatabaseProvider)).list();
});

class HeldBillRepository {
  HeldBillRepository(this.db);

  final LocalDatabase db;

  /// A tiny standalone table created on first use. It is deliberately outside
  /// the drift schema so held bills can be added without a schema migration.
  Future<void> _ensureTable() => db.customStatement(
    'CREATE TABLE IF NOT EXISTS held_pos_bills ('
    'id TEXT PRIMARY KEY, held_at INTEGER NOT NULL, payload TEXT NOT NULL)',
  );

  Future<List<HeldBill>> list() async {
    await _ensureTable();
    final rows = await db
        .customSelect(
          'SELECT payload FROM held_pos_bills ORDER BY held_at ASC',
        )
        .get();
    return [
      for (final row in rows)
        HeldBill.fromJson(
          jsonDecode(row.read<String>('payload')) as Map<String, dynamic>,
        ),
    ];
  }

  Future<void> save(HeldBill bill) async {
    await _ensureTable();
    await db.customStatement(
      'INSERT OR REPLACE INTO held_pos_bills (id, held_at, payload) '
      'VALUES (?, ?, ?)',
      [bill.id, bill.heldAt.millisecondsSinceEpoch, jsonEncode(bill.toJson())],
    );
  }

  Future<void> remove(String id) async {
    await _ensureTable();
    await db.customStatement('DELETE FROM held_pos_bills WHERE id = ?', [id]);
  }
}
