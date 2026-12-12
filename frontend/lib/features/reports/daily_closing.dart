import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

/// The nightly cash drawer (galla) position for one local day.
class DailyClosing {
  const DailyClosing({
    required this.day,
    required this.openingCashPaisa,
    required this.cashSalesPaisa,
    required this.wasooliPaisa,
    required this.expensesPaisa,
    required this.expenseCount,
    required this.invoiceCount,
  });

  final DateTime day;
  final int openingCashPaisa;
  final int cashSalesPaisa;
  final int wasooliPaisa;
  final int expensesPaisa;
  final int expenseCount;
  final int invoiceCount;

  int get expectedCashPaisa =>
      openingCashPaisa + cashSalesPaisa + wasooliPaisa - expensesPaisa;

  static DailyClosing emptyFor(DateTime day) => DailyClosing(
    day: day,
    openingCashPaisa: 0,
    cashSalesPaisa: 0,
    wasooliPaisa: 0,
    expensesPaisa: 0,
    expenseCount: 0,
    invoiceCount: 0,
  );
}

final dailyClosingProvider = StreamProvider<DailyClosing>((ref) {
  ref.keepAlive();
  final db = ref.watch(localDatabaseProvider);
  return db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          db.salesInvoices,
          db.journalEntries,
          db.journalLines,
          db.financialEntries,
        },
      )
      .watch()
      .asyncMap((_) => DailyClosingRepository(db).compute());
});

class DailyClosingRepository {
  DailyClosingRepository(this.db);

  final LocalDatabase db;

  Future<DailyClosing> compute() async {
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);

    final invoices =
        await (db.select(db.salesInvoices)..where(
              (row) => row.invoicedAt.isBiggerOrEqualValue(dayStart),
            ))
            .get();
    final cashSales = invoices.fold<int>(
      0,
      (sum, invoice) => sum + invoice.cashReceivedPaisa,
    );

    final priorJournals =
        await (db.select(db.journalEntries)..where(
              (row) => row.occurredAt.isSmallerThanValue(dayStart),
            ))
            .get();
    final priorIds = [for (final journal in priorJournals) journal.id];
    final openingLines = priorIds.isEmpty
        ? const <JournalLine>[]
        : await (db.select(db.journalLines)..where(
                (line) =>
                    line.journalId.isIn(priorIds) &
                    line.accountCode.equals('cash'),
              ))
              .get();
    final opening = openingLines.fold<int>(
      0,
      (sum, line) => sum + line.debitPaisa - line.creditPaisa,
    );

    final todayJournals =
        await (db.select(db.journalEntries)..where(
              (row) =>
                  row.occurredAt.isBiggerOrEqualValue(dayStart) &
                  row.sourceType.equals('customer_payment'),
            ))
            .get();
    final paymentIds = [for (final journal in todayJournals) journal.id];
    final paymentLines = paymentIds.isEmpty
        ? const <JournalLine>[]
        : await (db.select(db.journalLines)..where(
                (line) =>
                    line.journalId.isIn(paymentIds) &
                    line.accountCode.equals('cash'),
              ))
              .get();
    final wasooli = paymentLines.fold<int>(
      0,
      (sum, line) => sum + line.debitPaisa,
    );

    final entries =
        await (db.select(db.financialEntries)..where(
              (row) =>
                  row.occurredAt.isBiggerOrEqualValue(dayStart) &
                  row.kind.isIn(const [
                    'expense',
                    'shop_expense',
                    'reversal',
                  ]),
            ))
            .get();
    final reversed = {
      for (final entry in entries)
        if (entry.reversalOfId != null) entry.reversalOfId!,
    };
    var expenses = 0;
    var expenseCount = 0;
    for (final entry in entries) {
      if (entry.reversalOfId != null || reversed.contains(entry.id)) continue;
      if (entry.kind != 'expense' && entry.kind != 'shop_expense') continue;
      expenses += entry.amountPaisa;
      expenseCount++;
    }

    return DailyClosing(
      day: dayStart,
      openingCashPaisa: opening,
      cashSalesPaisa: cashSales,
      wasooliPaisa: wasooli,
      expensesPaisa: expenses,
      expenseCount: expenseCount,
      invoiceCount: invoices.length,
    );
  }
}

/// 1-tap stamped nightly closing sheet.
class DailyClosingPdfService {
  const DailyClosingPdfService();

  Future<Uint8List> generate(
    LocalBusinessProfileData profile,
    DailyClosing closing, {
    bool isUrdu = false,
  }) async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf'),
    );
    final color = PdfColor.fromInt(profile.brandColorArgb ?? 0xff047857);
    final stamp = profile.stampData == null
        ? null
        : pw.MemoryImage(profile.stampData!);
    final document = pw.Document(
      theme: pw.ThemeData.withFont(
        base: font,
        bold: font,
        italic: font,
        boldItalic: font,
      ),
    );
    String money(int paisa) => 'Rs. ${_rupees(paisa)}';

    pw.Widget row(String label, String value, {bool bold = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 5),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                label,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
              pw.Text(
                value,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
            ],
          ),
        );

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              profile.name.trim().isEmpty ? 'Shop' : profile.name,
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
            if (profile.address?.trim().isNotEmpty ?? false)
              pw.Text(profile.address!, style: const pw.TextStyle(fontSize: 9)),
            pw.Divider(color: color, thickness: 1),
            pw.SizedBox(height: 6),
            pw.Text(
              isUrdu ? 'روزانہ گلا بند' : 'Nightly Galla Closing',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              _date(closing.day),
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 12),
            row(
              isUrdu ? 'ابتدائی نقد' : 'Opening Cash',
              money(closing.openingCashPaisa),
            ),
            row(
              isUrdu ? 'آج کی نقد فروخت' : "Today's Cash Sales",
              money(closing.cashSalesPaisa),
            ),
            row(
              isUrdu ? 'آج کی وصولی' : "Today's Wasooli",
              money(closing.wasooliPaisa),
            ),
            row(
              isUrdu ? 'آج کے اخراجات' : "Today's Expenses",
              '- ${money(closing.expensesPaisa)}',
            ),
            pw.Divider(color: PdfColors.grey400),
            row(
              isUrdu ? 'دراز میں متوقع نقد' : 'Expected Cash in Drawer',
              money(closing.expectedCashPaisa),
              bold: true,
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              '${isUrdu ? 'بل' : 'Bills'}: ${closing.invoiceCount}   '
              '${isUrdu ? 'اخراجات' : 'Expenses'}: ${closing.expenseCount}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.Spacer(),
            pw.Divider(color: PdfColors.grey400),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      isUrdu ? 'دستخط' : 'Signature',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                    pw.SizedBox(height: 24),
                    pw.Container(
                      width: 120,
                      decoration: const pw.BoxDecoration(
                        border: pw.Border(
                          top: pw.BorderSide(color: PdfColors.grey600),
                        ),
                      ),
                    ),
                  ],
                ),
                if (stamp != null)
                  pw.Image(stamp, width: 74, height: 74)
                else
                  pw.Container(
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: color, width: 1.4),
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Text(
                      isUrdu ? 'تصدیق شدہ' : 'VERIFIED',
                      style: pw.TextStyle(
                        fontSize: 11,
                        color: color,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return Uint8List.fromList(await document.save());
  }

  static String _rupees(int paisa) {
    final negative = paisa < 0;
    final whole = (paisa.abs() ~/ 100).toString();
    final fraction = (paisa.abs() % 100).toString().padLeft(2, '0');
    final grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );
    return '${negative ? '-' : ''}$grouped.$fraction';
  }

  static String _date(DateTime day) =>
      '${day.day.toString().padLeft(2, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-${day.year}';
}
