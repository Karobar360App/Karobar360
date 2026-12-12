import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../audit/owner_audit.dart';
import '../products/product_repository.dart';
import 'sales_repository.dart';

/// Shared "Return / Exchange" action for any posted invoice (All Bills and
/// Reports). Restores stock, then credits the customer khata or pays cash.
Future<bool> showInvoiceReturnDialog(
  BuildContext context,
  WidgetRef ref,
  SalesInvoice invoice,
  bool isUrdu,
) async {
  String t(String en, String ur) => isUrdu ? ur : en;
  final repo = ref.read(salesRepositoryProvider);
  final db = ref.read(localDatabaseProvider);
  final items = await repo.invoiceItems(invoice.id);
  final products = await ref.read(productsProvider.future);
  if (!context.mounted || items.isEmpty) return false;
  final itemIds = [for (final item in items) item.id];
  final returnedRows = await (db.select(db.salesReturnItems)..where(
        (row) => row.invoiceItemId.isIn(itemIds),
      ))
      .get();
  final returnedByItem = <String, int>{};
  for (final row in returnedRows) {
    returnedByItem.update(
      row.invoiceItemId,
      (value) => value + row.quantityMicros,
      ifAbsent: () => row.quantityMicros,
    );
  }
  final quantities = [
    for (final item in items)
      TextEditingController(
        text: formatScaled(
          item.quantityMicros - (returnedByItem[item.id] ?? 0),
          scaleDigits: 6,
        ),
      ),
  ];
  final reason = TextEditingController(text: 'Return / Exchange');
  var cashRefund = false;
  if (!context.mounted) return false;
  final result =
      await showDialog<
        ({List<SalesReturnLineDraft> lines, String reason, bool refund})
      >(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, set) => AlertDialog(
            title: Text(t('Return / Exchange', 'واپسی / تبدیلی')),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t(
                        '${invoice.number} · stock goes back to the shelf.',
                        '${invoice.number} · مال واپس اسٹاک میں چلا جائے گا۔',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < items.length; i++) ...[
                      TextField(
                        controller: quantities[i],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              '${products.where((p) => p.product.id == items[i].productId).firstOrNull?.product.name ?? items[i].productId} · ${items[i].unitName}',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 4),
                    TextField(
                      controller: reason,
                      decoration: InputDecoration(
                        labelText: t('Reason', 'وجہ'),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: cashRefund,
                      onChanged: (value) => set(() => cashRefund = value),
                      title: Text(
                        t(
                          'Refund cash (otherwise khata credit)',
                          'نقد واپس کریں (ورنہ کھاتے میں کریڈٹ)',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(t('Cancel', 'منسوخ')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, (
                  lines: [
                    for (var i = 0; i < items.length; i++)
                      if ((parseScaled(
                                quantities[i].text,
                                scaleDigits: 6,
                              ) ??
                              0) >
                          0)
                        SalesReturnLineDraft(
                          invoiceItemId: items[i].id,
                          quantityMicros: parseScaled(
                            quantities[i].text,
                            scaleDigits: 6,
                          )!,
                        ),
                  ],
                  reason: reason.text,
                  refund: cashRefund,
                )),
                child: Text(t('Post return', 'واپسی پوسٹ کریں')),
              ),
            ],
          ),
        ),
      );
  for (final controller in quantities) {
    controller.dispose();
  }
  reason.dispose();
  if (result == null || !context.mounted) return false;
  if (result.lines.isEmpty) return false;
  try {
    await repo.postReturn(
      invoiceId: invoice.id,
      lines: result.lines,
      reason: result.reason.trim().isEmpty
          ? 'Return / Exchange'
          : result.reason.trim(),
      goodsAccepted: true,
      cashRefund: result.refund,
      idempotencyKey: 'return-${DateTime.now().microsecondsSinceEpoch}',
    );
    await logOwnerActivity(
      ref,
      action: 'return',
      entityType: 'sales_invoice',
      entityId: invoice.id,
      detail:
          '${result.refund ? 'Cash refund' : 'Khata credit'} return on '
          '${invoice.number}',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'Return posted. Stock restored and account credited.',
              'واپسی درج ہو گئی۔ اسٹاک واپس اور کھاتہ کریڈٹ ہو گیا۔',
            ),
          ),
        ),
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
      );
    }
    return false;
  }
}
