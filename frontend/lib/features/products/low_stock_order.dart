import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/local_database.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/pdf_actions.dart';
import '../purchases/purchase_repository.dart';
import '../settings/business_profile_repository.dart';
import '../suppliers/supplier_repository.dart';
import 'product_repository.dart';

/// Opens the 1-tap low-stock purchase order sheet.
///
/// It gathers low-stock and expiring items, lets the owner adjust quantities,
/// then sends the order by WhatsApp or a clean Purchase Order PDF.
Future<void> showLowStockOrderDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isUrdu,
}) async {
  final products = await ref.read(productsProvider.future);
  final inventory = await ref.read(inventorySummaryProvider.future);
  final suppliers = await ref.read(suppliersProvider.future);
  final profile = ref.read(activeBusinessProfileProvider).value;
  if (!context.mounted) return;

  final stockById = <String, int>{
    for (final row in inventory) row.product.id: row.quantityMicros,
  };
  final now = DateTime.now();
  final lines = <_OrderLine>[];
  for (final record in products) {
    final product = record.product;
    if (!product.isActive || product.isService) continue;
    final stock = stockById[product.id] ?? 0;
    final low = stock <= product.minimumStockMicros;
    final expiring =
        product.expiryDate != null &&
        product.expiryDate!.difference(now).inDays <= 30;
    if (!low && !expiring) continue;
    final target = product.minimumStockMicros * 2;
    final suggestion = (target - stock).clamp(1, 9999999);
    lines.add(_OrderLine(product: product, quantity: suggestion));
  }
  if (lines.isEmpty) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isUrdu
              ? 'کوئی کم یا ختم ہونے والی شے نہیں ملی۔'
              : 'No low-stock or expiring items found.',
        ),
      ),
    );
    return;
  }
  final activeSuppliers = suppliers.where((s) => s.isActive).toList();
  var supplierId = activeSuppliers.isEmpty ? null : activeSuppliers.first.id;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        final supplier = activeSuppliers
            .where((s) => s.id == supplierId)
            .firstOrNull;
        return AlertDialog(
          title: Text(
            isUrdu ? 'کم اسٹاک کا آرڈر' : 'Order Low Stock',
          ),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isUrdu
                        ? 'مقدار درست کریں، پھر واٹس ایپ یا پی ڈی ایف بھیجیں۔'
                        : 'Adjust quantities, then send by WhatsApp or PDF.',
                  ),
                  const SizedBox(height: 12),
                  if (activeSuppliers.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: supplierId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: isUrdu ? 'سپلائر' : 'Supplier',
                      ),
                      items: [
                        for (final item in activeSuppliers)
                          DropdownMenuItem(
                            value: item.id,
                            child: Text(
                              item.phone == null
                                  ? item.name
                                  : '${item.name} · ${item.phone}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => supplierId = value),
                    )
                  else
                    Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.warning_amber_rounded,
                          color: AppTheme.amber,
                        ),
                        title: Text(
                          isUrdu
                              ? 'پہلے سپلائر شامل کریں'
                              : 'Add a supplier first for WhatsApp orders.',
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  for (final line in lines)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        line.product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        isUrdu
                            ? 'اسٹاک ${formatScaled(stockById[line.product.id] ?? 0, scaleDigits: 6)} ${line.product.baseUnit}'
                            : 'In stock ${formatScaled(stockById[line.product.id] ?? 0, scaleDigits: 6)} ${line.product.baseUnit}',
                      ),
                      trailing: SizedBox(
                        width: 110,
                        child: TextFormField(
                          initialValue: formatScaled(
                            line.quantity,
                            scaleDigits: 6,
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isUrdu ? 'مقدار' : 'Qty',
                          ),
                          onChanged: (value) {
                            final parsed = parseScaled(
                              value,
                              scaleDigits: 6,
                            );
                            if (parsed != null && parsed > 0) {
                              line.quantity = parsed;
                            }
                          },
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
              child: Text(isUrdu ? 'بند کریں' : 'Close'),
            ),
            OutlinedButton.icon(
              onPressed: () => _sendWhatsApp(
                dialogContext,
                supplier,
                lines,
                profile?.name ?? '',
                isUrdu,
              ),
              icon: const Icon(Icons.chat_outlined),
              label: Text(isUrdu ? 'واٹس ایپ آرڈر' : 'WhatsApp Order'),
            ),
            FilledButton.icon(
              onPressed: profile == null
                  ? null
                  : () => _printPdf(
                      dialogContext,
                      profile,
                      supplier,
                      lines,
                      isUrdu,
                    ),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(isUrdu ? 'آرڈر پی ڈی ایف' : 'Purchase Order PDF'),
            ),
          ],
        );
      },
    ),
  );
}

class _OrderLine {
  _OrderLine({required this.product, required this.quantity});
  final Product product;
  int quantity;
}

Future<void> _sendWhatsApp(
  BuildContext context,
  Supplier? supplier,
  List<_OrderLine> lines,
  String shopName,
  bool isUrdu,
) async {
  final phone = (supplier?.phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  final buffer = StringBuffer()
    ..writeln(isUrdu ? 'نیا آرڈر — $shopName' : 'New order — $shopName')
    ..writeln();
  for (final line in lines) {
    buffer.writeln(
      '• ${line.product.name} — '
      '${formatScaled(line.quantity, scaleDigits: 6)} ${line.product.baseUnit}',
    );
  }
  final uri = phone.isEmpty
      ? Uri.parse('https://wa.me/?text=${Uri.encodeComponent(buffer.toString())}')
      : Uri.parse(
          'https://wa.me/$phone?text=${Uri.encodeComponent(buffer.toString())}',
        );
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isUrdu
              ? 'واٹس ایپ نہیں کھل سکا۔'
              : 'WhatsApp could not be opened.',
        ),
      ),
    );
  }
}

Future<void> _printPdf(
  BuildContext context,
  LocalBusinessProfileData profile,
  Supplier? supplier,
  List<_OrderLine> lines,
  bool isUrdu,
) async {
  final document = pw.Document();
  final color = PdfColor.fromInt(profile.brandColorArgb ?? 0xff047857);
  final now = DateTime.now();
  final date =
      '${now.day.toString().padLeft(2, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-${now.year}';
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                profile.name,
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                  color: color,
                ),
              ),
              pw.Text(
                isUrdu ? 'خریداری آرڈر' : 'PURCHASE ORDER',
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${isUrdu ? 'تاریخ' : 'Date'}: $date',
            style: const pw.TextStyle(fontSize: 10),
          ),
          if (supplier != null) ...[
            pw.SizedBox(height: 10),
            pw.Text(
              '${isUrdu ? 'سپلائر' : 'Supplier'}: ${supplier.name}',
              style: const pw.TextStyle(fontSize: 11),
            ),
            if (supplier.phone != null)
              pw.Text(
                '${isUrdu ? 'فون' : 'Phone'}: ${supplier.phone}',
                style: const pw.TextStyle(fontSize: 10),
              ),
          ],
          pw.SizedBox(height: 14),
          pw.Divider(color: color),
          pw.TableHelper.fromTextArray(
            headers: [
              '#',
              isUrdu ? 'شے' : 'Item',
              isUrdu ? 'کوڈ' : 'Code',
              isUrdu ? 'مقدار' : 'Qty',
              isUrdu ? 'یونٹ' : 'Unit',
            ],
            data: [
              for (var i = 0; i < lines.length; i++)
                [
                  '${i + 1}',
                  lines[i].product.name,
                  lines[i].product.sku,
                  formatScaled(lines[i].quantity, scaleDigits: 6),
                  lines[i].product.baseUnit,
                ],
            ],
            headerDecoration: pw.BoxDecoration(color: color),
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 10),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            isUrdu
                ? 'براہ کرم یہ آرڈر جلد بھیجیں۔ شکریہ۔'
                : 'Please supply this order at the earliest. Thank you.',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ],
      ),
    ),
  );
  final bytes = await document.save();
  if (!context.mounted) return;
  await printOrSharePdf(
    context,
    bytes: bytes,
    filename: 'purchase-order-$date.pdf',
    isUrdu: isUrdu,
  );
}
