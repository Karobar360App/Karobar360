import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/database/local_database.dart';

class InvoicePdfLine {
  const InvoicePdfLine({
    required this.productName,
    required this.quantityMicros,
    required this.unitName,
    required this.ratePaisa,
    this.discountPaisa = 0,
    this.customTag,
    this.customFields = const {},
    this.serialOrImei,
  });

  final String productName;
  final int quantityMicros;
  final String unitName;
  final int ratePaisa;
  final int discountPaisa;
  final String? customTag;
  final Map<String, String> customFields;

  /// Serial number / IMEI printed under the item on Mobile / Electronics bills.
  final String? serialOrImei;

  int get totalPaisa => _roundMoney(quantityMicros, ratePaisa) - discountPaisa;
  String get description => [
    productName,
    if (customTag != null && customTag!.trim().isNotEmpty) customTag!.trim(),
    if (serialOrImei != null && serialOrImei!.trim().isNotEmpty)
      'Serial/IMEI: ${serialOrImei!.trim()}',
    for (final entry in customFields.entries)
      if (entry.value.trim().isNotEmpty) '${entry.key}: ${entry.value.trim()}',
  ].join('\n');
}

class InvoicePdfDocument {
  const InvoicePdfDocument({
    required this.title,
    required this.number,
    required this.issuedAt,
    required this.customerName,
    this.customerAccountCode = '',
    required this.customerPhone,
    required this.lines,
    required this.subtotalPaisa,
    required this.discountPaisa,
    required this.totalPaisa,
    required this.paidPaisa,
    required this.previousBalancePaisa,
    required this.remainingReceivablePaisa,
    this.khataCurrentBillPaisa,
    this.isInvoice = true,
    this.isUrdu,
  });

  final String title;
  final String number;
  final DateTime issuedAt;
  final String customerName;
  final String customerAccountCode;
  final String? customerPhone;
  final List<InvoicePdfLine> lines;
  final int subtotalPaisa;
  final int discountPaisa;
  final int totalPaisa;
  final int paidPaisa;
  final int previousBalancePaisa;
  final int remainingReceivablePaisa;
  final int? khataCurrentBillPaisa;
  final bool isInvoice;
  final bool? isUrdu;
}

/// One invoice line covered by a Wasooli (customer payment) receipt.
class ReceiptAllocationLine {
  const ReceiptAllocationLine({
    required this.invoiceNumber,
    required this.amountPaisa,
  });

  final String invoiceNumber;
  final int amountPaisa;
}

/// Official stamped receipt for a Wasooli (customer payment) entry.
class PaymentReceiptDocument {
  const PaymentReceiptDocument({
    required this.number,
    required this.receivedAt,
    required this.customerName,
    this.customerAccountCode = '',
    required this.customerPhone,
    required this.amountPaisa,
    this.method,
    this.reference,
    this.allocations = const [],
    required this.previousBalancePaisa,
    required this.remainingBalancePaisa,
    this.isUrdu,
  });

  final String number;
  final DateTime receivedAt;
  final String customerName;
  final String customerAccountCode;
  final String? customerPhone;
  final int amountPaisa;
  final String? method;
  final String? reference;
  final List<ReceiptAllocationLine> allocations;
  final int previousBalancePaisa;
  final int remainingBalancePaisa;
  final bool? isUrdu;
}

class InvoicePdfService {
  const InvoicePdfService();

  Future<Uint8List> generate(
    LocalBusinessProfileData profile,
    InvoicePdfDocument invoice, {
    bool thermal = false,
  }) async {
    final isUrdu = invoice.isUrdu ?? profile.language == 'ur';
    final details = _profileDetails(profile);
    final urduName = details['nameUrdu'];
    final tagline = details['tagline'];
    final phone = details['phone'];
    final city = details['city'];
    final color = PdfColor.fromInt(profile.brandColorArgb ?? 0xff047857);
    final urduFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf'),
    );
    final logo = profile.logoData == null
        ? null
        : pw.MemoryImage(profile.logoData!);
    // The shop owner can hide the official stamp in business settings.
    final stampEnabled = details['showOfficialStamp'] != false;
    final stampImage = (!stampEnabled || profile.stampData == null)
        ? null
        : pw.MemoryImage(profile.stampData!);
    final format = thermal
        ? PdfPageFormat(
            80 * PdfPageFormat.mm,
            (180 + invoice.lines.length * 13) * PdfPageFormat.mm,
            marginAll: 4 * PdfPageFormat.mm,
          )
        : PdfPageFormat.a4;
    final document = pw.Document(
      theme: pw.ThemeData.withFont(
        base: urduFont,
        bold: urduFont,
        italic: urduFont,
        boldItalic: urduFont,
      ),
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: format,
        margin: pw.EdgeInsets.all(thermal ? 4 * PdfPageFormat.mm : 34),
        header: (_) => _header(
          profile: profile,
          logo: logo,
          urduName: urduName is String ? urduName : null,
          urduFont: urduFont,
          tagline: tagline is String ? tagline : null,
          phone: phone is String ? phone : null,
          city: city is String ? city : null,
          color: color,
          thermal: thermal,
          isUrdu: isUrdu,
        ),
        footer: (_) => !stampEnabled
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(top: 10),
                child: pw.Center(
                  child: _stamp(
                    profile: profile,
                    stampImage: stampImage,
                    invoice: invoice,
                    city: city is String ? city : null,
                    phone: phone is String ? phone : null,
                    status:
                        invoice.isInvoice &&
                            invoice.paidPaisa >= invoice.totalPaisa
                        ? isUrdu
                              ? 'ادا شدہ'
                              : 'PAID'
                        : isUrdu
                        ? 'تصدیق شدہ'
                        : 'VERIFIED',
                    color: color,
                    thermal: thermal,
                    isUrdu: isUrdu,
                  ),
                ),
              ),
        build: (_) => [
          pw.Divider(color: color, thickness: 1.2),
          _documentHeading(invoice, color, thermal, isUrdu),
          pw.SizedBox(height: 8),
          _customerDetails(invoice, thermal, isUrdu),
          pw.SizedBox(height: 12),
          _itemTable(invoice.lines, color, thermal, isUrdu),
          pw.SizedBox(height: 12),
          _invoiceTotals(invoice, color, profile.currencyCode, thermal, isUrdu),
          pw.SizedBox(height: 12),
          _khataSummary(invoice, color, profile.currencyCode, thermal, isUrdu),
          pw.SizedBox(height: 12),
          _verificationBlock(invoice, profile, color, thermal, isUrdu),
        ],
      ),
    );

    return Uint8List.fromList(await document.save());
  }

  /// Real QR code for 1-tap verification of the printed bill.
  /// Payload: `Invoice# | ShopName | DateTime | GrandTotal`.
  pw.Widget _verificationBlock(
    InvoicePdfDocument invoice,
    LocalBusinessProfileData profile,
    PdfColor color,
    bool thermal,
    bool isUrdu,
  ) {
    final payload =
        '${invoice.number} | ${profile.name.trim()} | '
        '${_verificationDate(invoice.issuedAt)} | '
        '${(invoice.totalPaisa / 100).toStringAsFixed(2)}';
    final details = _profileDetails(profile);
    final paymentQr = (details['paymentQrValue'] as String? ?? '').trim();
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                isUrdu
                    ? 'بل کی تصدیق کے لیے کیو آر کوڈ اسکین کریں۔'
                    : 'Scan the QR code to verify this bill.',
                style: pw.TextStyle(
                  fontSize: thermal ? 7 : 9,
                  color: PdfColors.grey600,
                ),
              ),
              if (paymentQr.isNotEmpty) ...[
                pw.SizedBox(height: 8),
                pw.Text(
                  isUrdu ? 'ادائیگی کے لیے اسکین کریں' : 'Scan to Pay',
                  style: pw.TextStyle(
                    fontSize: thermal ? 8 : 10,
                    fontWeight: pw.FontWeight.bold,
                    color: color,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  paymentQr,
                  style: pw.TextStyle(
                    fontSize: thermal ? 7 : 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ],
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: payload,
              width: thermal ? 44 : 56,
              height: thermal ? 44 : 56,
              color: color,
            ),
            if (paymentQr.isNotEmpty) ...[
              pw.SizedBox(height: 4),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: paymentQr,
                width: thermal ? 40 : 48,
                height: thermal ? 40 : 48,
                color: PdfColors.black,
              ),
            ],
          ],
        ),
      ],
    );
  }

  static String _verificationDate(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(local.day)}-${two(local.month)}-${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<Uint8List> generateActiveDuesStatementPdf(
    LocalBusinessProfileData profile, {
    required String customerName,
    required String accountCode,
    required String? phone,
    required List<({String invoiceNumber, int amountPaisa, DateTime? dueDate})>
    unpaidInvoices,
    required int totalBalancePaisa,
    bool isUrdu = false,
  }) async {
    // Reuse simple generation by building an InvoicePdfDocument-like minimal PDF.
    final urdu = isUrdu;
    final color = PdfColor.fromInt(profile.brandColorArgb ?? 0xff047857);
    final urduFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf'),
    );
    final details = _profileDetails(profile);
    final logo = profile.logoData == null
        ? null
        : pw.MemoryImage(profile.logoData!);
    final stampEnabled = details['showOfficialStamp'] != false;
    final stampImage = (!stampEnabled || profile.stampData == null)
        ? null
        : pw.MemoryImage(profile.stampData!);
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: urduFont,
        bold: urduFont,
        italic: urduFont,
        boldItalic: urduFont,
      ),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _header(
              profile: profile,
              logo: logo,
              urduName: details['nameUrdu'] is String
                  ? details['nameUrdu'] as String
                  : null,
              urduFont: urduFont,
              tagline: details['tagline'] is String
                  ? details['tagline'] as String
                  : null,
              phone: details['phone'] is String
                  ? details['phone'] as String
                  : null,
              city: details['city'] is String
                  ? details['city'] as String
                  : null,
              color: color,
              thermal: false,
              isUrdu: urdu,
            ),
            pw.SizedBox(height: 10),
            pw.Divider(color: color, thickness: 1.2),
            pw.Text(
              urdu ? 'بقایا بل اسٹیٹمنٹ' : 'ACTIVE DUES STATEMENT',
              style: pw.TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              _dateTime(DateTime.now()),
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 8),
            pw.Text('$accountCode · $customerName'),
            if (phone != null && phone.trim().isNotEmpty) pw.Text(phone.trim()),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(),
              children: [
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text(
                        urdu ? 'انوائس' : 'Invoice',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text(
                        urdu ? 'رقم' : 'Amount',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(4),
                      child: pw.Text(
                        urdu ? 'آخری تاریخ' : 'Due',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                for (final inv in unpaidInvoices)
                  pw.TableRow(
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(inv.invoiceNumber),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          (inv.amountPaisa / 100).toStringAsFixed(2),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Text(
                          inv.dueDate == null
                              ? ''
                              : '${inv.dueDate!.day}/${inv.dueDate!.month}/${inv.dueDate!.year}',
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Text(
              '${urdu ? 'کل بقایا' : 'Total Outstanding'}: ${(totalBalancePaisa / 100).toStringAsFixed(2)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            if (stampEnabled) ...[
              pw.SizedBox(height: 18),
              pw.Center(
                child: _stamp(
                  profile: profile,
                  stampImage: stampImage,
                  invoice: InvoicePdfDocument(
                    title: urdu ? 'کھاتہ گوشوارہ' : 'KHATA STATEMENT',
                    number: accountCode,
                    issuedAt: DateTime.now(),
                    customerName: customerName,
                    customerAccountCode: accountCode,
                    customerPhone: phone,
                    lines: const [],
                    subtotalPaisa: totalBalancePaisa,
                    discountPaisa: 0,
                    totalPaisa: totalBalancePaisa,
                    paidPaisa: 0,
                    previousBalancePaisa: totalBalancePaisa,
                    remainingReceivablePaisa: totalBalancePaisa,
                    isUrdu: urdu,
                  ),
                  city: details['city'] is String
                      ? details['city'] as String
                      : null,
                  phone: details['phone'] is String
                      ? details['phone'] as String
                      : null,
                  status: urdu ? 'کھاتہ تصدیق شدہ' : 'KHATA VERIFIED',
                  color: color,
                  thermal: false,
                  isUrdu: urdu,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return Uint8List.fromList(await doc.save());
  }

  /// Official stamped Wasooli receipt: letterhead, logo, exact date and time,
  /// the paid invoice lines and the remaining khata balance.
  Future<Uint8List> generateReceipt(
    LocalBusinessProfileData profile,
    PaymentReceiptDocument receipt,
  ) async {
    final isUrdu = receipt.isUrdu ?? profile.language == 'ur';
    final details = _profileDetails(profile);
    final color = PdfColor.fromInt(profile.brandColorArgb ?? 0xff047857);
    final urduFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic.ttf'),
    );
    final logo = profile.logoData == null
        ? null
        : pw.MemoryImage(profile.logoData!);
    final stampEnabled = details['showOfficialStamp'] != false;
    final stampImage = (!stampEnabled || profile.stampData == null)
        ? null
        : pw.MemoryImage(profile.stampData!);
    final document = pw.Document(
      theme: pw.ThemeData.withFont(
        base: urduFont,
        bold: urduFont,
        italic: urduFont,
        boldItalic: urduFont,
      ),
    );
    final stampInvoice = InvoicePdfDocument(
      title: isUrdu ? 'وصولی رسید' : 'WASOOLI RECEIPT',
      number: receipt.number,
      issuedAt: receipt.receivedAt,
      customerName: receipt.customerName,
      customerAccountCode: receipt.customerAccountCode,
      customerPhone: receipt.customerPhone,
      lines: const [],
      subtotalPaisa: receipt.amountPaisa,
      discountPaisa: 0,
      totalPaisa: receipt.amountPaisa,
      paidPaisa: receipt.amountPaisa,
      previousBalancePaisa: receipt.previousBalancePaisa,
      remainingReceivablePaisa: receipt.remainingBalancePaisa,
      isUrdu: isUrdu,
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.all(34),
        header: (_) => _header(
          profile: profile,
          logo: logo,
          urduName: details['nameUrdu'] is String
              ? details['nameUrdu'] as String
              : null,
          urduFont: urduFont,
          tagline: details['tagline'] is String
              ? details['tagline'] as String
              : null,
          phone: details['phone'] is String ? details['phone'] as String : null,
          city: details['city'] is String ? details['city'] as String : null,
          color: color,
          thermal: false,
          isUrdu: isUrdu,
        ),
        footer: (_) => !stampEnabled
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(top: 10),
                child: pw.Center(
                  child: _stamp(
                    profile: profile,
                    stampImage: stampImage,
                    invoice: stampInvoice,
                    city: details['city'] is String
                        ? details['city'] as String
                        : null,
                    phone: details['phone'] is String
                        ? details['phone'] as String
                        : null,
                    status: isUrdu ? 'رقم موصول' : 'AMOUNT RECEIVED',
                    color: color,
                    thermal: false,
                    isUrdu: isUrdu,
                  ),
                ),
              ),
        build: (_) => [
          pw.Divider(color: color, thickness: 1.2),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                isUrdu ? 'وصولی رسید' : 'WASOOLI RECEIPT',
                style: pw.TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    receipt.number,
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    _dateTime(receipt.receivedAt),
                    style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  isUrdu ? 'گاہک' : 'RECEIVED FROM',
                  style: pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  receipt.customerAccountCode.isEmpty
                      ? receipt.customerName
                      : '${receipt.customerAccountCode} · ${receipt.customerName}',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (receipt.customerPhone?.trim().isNotEmpty == true)
                  pw.Text(
                    receipt.customerPhone!.trim(),
                    style: pw.TextStyle(fontSize: 9),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.6),
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: color),
                children: [
                  _cell(isUrdu ? 'تفصیل' : 'Description', 9, false),
                  _cell(
                    isUrdu ? 'رقم' : 'Amount',
                    9,
                    false,
                    align: pw.TextAlign.right,
                  ),
                ],
              ),
              for (final line in receipt.allocations)
                pw.TableRow(
                  children: [
                    _cell(
                      isUrdu
                          ? 'انوائس ${line.invoiceNumber}'
                          : 'Invoice ${line.invoiceNumber}',
                      9,
                      false,
                    ),
                    _cell(
                      _money(
                        line.amountPaisa,
                        profile.currencyCode,
                        isUrdu: isUrdu,
                      ),
                      9,
                      false,
                      align: pw.TextAlign.right,
                    ),
                  ],
                ),
              if (receipt.allocations.isEmpty)
                pw.TableRow(
                  children: [
                    _cell(
                      isUrdu ? 'کھاتے میں وصولی' : 'Khata payment',
                      9,
                      false,
                    ),
                    _cell(
                      _money(
                        receipt.amountPaisa,
                        profile.currencyCode,
                        isUrdu: isUrdu,
                      ),
                      9,
                      false,
                      align: pw.TextAlign.right,
                    ),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          _amountRow(
            isUrdu ? 'کل موصول' : 'TOTAL RECEIVED',
            receipt.amountPaisa,
            profile.currencyCode,
            false,
            isUrdu,
            bold: true,
            color: color,
          ),
          if ((receipt.method ?? '').trim().isNotEmpty)
            pw.Text(
              '${isUrdu ? 'طریقہ' : 'Method'}: ${receipt.method!.trim()}',
              style: pw.TextStyle(fontSize: 9),
            ),
          if ((receipt.reference ?? '').trim().isNotEmpty)
            pw.Text(
              '${isUrdu ? 'حوالہ' : 'Reference'}: ${receipt.reference!.trim()}',
              style: pw.TextStyle(fontSize: 9),
            ),
          pw.SizedBox(height: 10),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: color, width: 1),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              children: [
                _amountRow(
                  isUrdu ? 'پچھلا بقایا' : 'Previous balance',
                  receipt.previousBalancePaisa,
                  profile.currencyCode,
                  false,
                  isUrdu,
                ),
                _amountRow(
                  isUrdu ? 'باقی ادھار' : 'Remaining receivable',
                  receipt.remainingBalancePaisa,
                  profile.currencyCode,
                  false,
                  isUrdu,
                  bold: true,
                  color: color,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Uint8List.fromList(await document.save());
  }

  pw.Widget _header({
    required LocalBusinessProfileData profile,
    required pw.MemoryImage? logo,
    required String? urduName,
    required pw.Font urduFont,
    required String? tagline,
    required String? phone,
    required String? city,
    required PdfColor color,
    required bool thermal,
    required bool isUrdu,
  }) {
    final urduBusinessName = urduName?.trim();
    final name = isUrdu && urduBusinessName?.isNotEmpty == true
        ? urduBusinessName!
        : profile.name.trim().isEmpty
        ? (isUrdu ? 'کاروبار' : 'Business')
        : profile.name.trim();
    final initials = name
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => String.fromCharCode(word.runes.first))
        .join()
        .toUpperCase();
    final logoWidget = pw.Container(
      width: thermal ? 38 : 54,
      height: thermal ? 38 : 54,
      padding: const pw.EdgeInsets.all(4),
      decoration: pw.BoxDecoration(
        color: color,
        border: pw.Border.all(color: PdfColors.white, width: 1.5),
        borderRadius: pw.BorderRadius.circular(12),
      ),
      child: pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.white, width: 0.8),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: logo == null
            ? pw.Center(
                child: pw.Text(
                  initials.isEmpty ? (isUrdu ? 'ک' : 'B') : initials,
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: thermal ? 12 : 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              )
            : pw.Center(
                child: pw.Image(
                  logo,
                  width: thermal ? 27 : 42,
                  height: thermal ? 27 : 42,
                  fit: pw.BoxFit.contain,
                ),
              ),
      ),
    );
    final contacts = [
      if (phone != null && phone.trim().isNotEmpty) phone.trim(),
      if (profile.address?.trim().isNotEmpty == true) profile.address!.trim(),
      if (city != null && city.trim().isNotEmpty) city.trim(),
    ].join(' | ');

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        logoWidget,
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                name,
                maxLines: 2,
                style: pw.TextStyle(
                  color: color,
                  fontSize: thermal ? 14 : 22,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (!isUrdu && urduName is String && urduName.trim().isNotEmpty)
                pw.Directionality(
                  textDirection: pw.TextDirection.rtl,
                  child: pw.Text(
                    urduName.trim(),
                    textAlign: pw.TextAlign.left,
                    style: pw.TextStyle(
                      font: urduFont,
                      color: color,
                      fontSize: thermal ? 11 : 16,
                    ),
                  ),
                ),
              if (tagline != null && tagline.trim().isNotEmpty)
                pw.Text(
                  tagline.trim(),
                  style: pw.TextStyle(
                    fontSize: thermal ? 7 : 10,
                    color: PdfColors.grey700,
                    fontStyle: pw.FontStyle.italic,
                  ),
                ),
              if (contacts.isNotEmpty)
                pw.Text(
                  contacts,
                  maxLines: thermal ? 3 : 2,
                  style: pw.TextStyle(
                    fontSize: thermal ? 6 : 9,
                    color: PdfColors.grey700,
                  ),
                ),
              pw.Text(
                isUrdu && profile.currencyCode.toUpperCase() == 'PKR'
                    ? 'پاکستانی روپیہ'
                    : profile.currencyCode,
                style: pw.TextStyle(
                  fontSize: thermal ? 6 : 8,
                  color: color,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _documentHeading(
    InvoicePdfDocument invoice,
    PdfColor color,
    bool thermal,
    bool isUrdu,
  ) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Directionality(
          textDirection: isUrdu ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          child: pw.Text(
            invoice.title.toUpperCase(),
            style: pw.TextStyle(
              color: color,
              fontSize: thermal ? 11 : 16,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      ),
      pw.SizedBox(width: 8),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            invoice.number,
            style: pw.TextStyle(
              fontSize: thermal ? 8 : 11,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            _dateTime(invoice.issuedAt),
            style: pw.TextStyle(
              fontSize: thermal ? 6 : 9,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
    ],
  );

  pw.Widget _customerDetails(
    InvoicePdfDocument invoice,
    bool thermal,
    bool isUrdu,
  ) => pw.Container(
    width: double.infinity,
    padding: pw.EdgeInsets.all(thermal ? 6 : 10),
    decoration: pw.BoxDecoration(
      color: PdfColors.grey100,
      borderRadius: pw.BorderRadius.circular(5),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Directionality(
          textDirection: isUrdu ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          child: pw.Text(
            isUrdu ? 'بل وصول کرنے والا' : 'BILL TO',
            style: pw.TextStyle(
              fontSize: thermal ? 6 : 8,
              color: PdfColors.grey700,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Text(
          invoice.customerAccountCode.isEmpty
              ? invoice.customerName
              : '${invoice.customerAccountCode} · ${invoice.customerName}',
          style: pw.TextStyle(
            fontSize: thermal ? 8 : 11,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        if (invoice.customerPhone?.trim().isNotEmpty == true)
          pw.Text(
            invoice.customerPhone!.trim(),
            style: pw.TextStyle(fontSize: thermal ? 7 : 9),
          ),
      ],
    ),
  );

  pw.Widget _itemTable(
    List<InvoicePdfLine> lines,
    PdfColor color,
    bool thermal,
    bool isUrdu,
  ) {
    final columns = thermal
        ? const [
            pw.FlexColumnWidth(2.4),
            pw.FlexColumnWidth(0.7),
            pw.FlexColumnWidth(0.8),
            pw.FlexColumnWidth(1.1),
            pw.FlexColumnWidth(1.2),
          ]
        : const [
            pw.FlexColumnWidth(3.2),
            pw.FlexColumnWidth(0.8),
            pw.FlexColumnWidth(1.1),
            pw.FlexColumnWidth(1.3),
            pw.FlexColumnWidth(1.5),
          ];
    final fontSize = thermal ? 6.2 : 9.0;
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: color),
        children: [
          for (final title
              in isUrdu
                  ? ['سامان', 'مقدار', 'اکائی', 'قیمت', 'کل']
                  : ['Product', 'Qty', 'Unit', 'Rate', 'Total'])
            pw.Padding(
              padding: pw.EdgeInsets.all(thermal ? 3 : 6),
              child: pw.Directionality(
                textDirection: isUrdu
                    ? pw.TextDirection.rtl
                    : pw.TextDirection.ltr,
                child: pw.Text(
                  title,
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: fontSize,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
      for (final line in lines)
        pw.TableRow(
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
            ),
          ),
          children: [
            _cell(line.description, fontSize, thermal),
            _cell(_quantity(line.quantityMicros), fontSize, thermal),
            _cell(line.unitName, fontSize, thermal),
            _cell(
              _money(line.ratePaisa, '', isUrdu: isUrdu),
              fontSize,
              thermal,
              align: pw.TextAlign.right,
            ),
            _cell(
              _money(line.totalPaisa, '', isUrdu: isUrdu),
              fontSize,
              thermal,
              align: pw.TextAlign.right,
            ),
          ],
        ),
    ];
    return pw.Table(
      columnWidths: {for (var i = 0; i < columns.length; i++) i: columns[i]},
      children: rows,
    );
  }

  pw.Widget _cell(
    String value,
    double fontSize,
    bool thermal, {
    pw.TextAlign align = pw.TextAlign.left,
  }) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(
      horizontal: thermal ? 2 : 5,
      vertical: thermal ? 4 : 7,
    ),
    child: pw.Text(
      value,
      textAlign: align,
      style: pw.TextStyle(fontSize: fontSize),
    ),
  );

  pw.Widget _invoiceTotals(
    InvoicePdfDocument invoice,
    PdfColor color,
    String currency,
    bool thermal,
    bool isUrdu,
  ) => pw.Column(
    children: [
      _amountRow(
        isUrdu ? 'ذیلی کل' : 'Subtotal',
        invoice.subtotalPaisa,
        currency,
        thermal,
        isUrdu,
      ),
      _amountRow(
        isUrdu ? 'رعایت' : 'Discount',
        -invoice.discountPaisa,
        currency,
        thermal,
        isUrdu,
      ),
      pw.Container(
        padding: pw.EdgeInsets.symmetric(vertical: thermal ? 5 : 8),
        decoration: pw.BoxDecoration(
          border: pw.Border(
            top: pw.BorderSide(color: color, width: 1),
            bottom: pw.BorderSide(color: color, width: 1),
          ),
        ),
        child: _amountRow(
          isUrdu ? 'کل رقم' : 'TOTAL',
          invoice.totalPaisa,
          currency,
          thermal,
          isUrdu,
          bold: true,
          color: color,
        ),
      ),
      _amountRow(
        isUrdu ? 'ادا شدہ رقم' : 'Paid amount',
        invoice.paidPaisa,
        currency,
        thermal,
        isUrdu,
      ),
    ],
  );

  pw.Widget _khataSummary(
    InvoicePdfDocument invoice,
    PdfColor color,
    String currency,
    bool thermal,
    bool isUrdu,
  ) => pw.Container(
    width: double.infinity,
    padding: pw.EdgeInsets.all(thermal ? 6 : 10),
    decoration: pw.BoxDecoration(
      color: PdfColor.fromInt(
        (0x18 << 24) |
            ((color.red * 255).round() << 16) |
            ((color.green * 255).round() << 8) |
            (color.blue * 255).round(),
      ),
      border: pw.Border.all(color: color, width: 1),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Directionality(
          textDirection: isUrdu ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          child: pw.Text(
            isUrdu ? 'کھاتے کا خلاصہ' : 'LEDGER SUMMARY',
            style: pw.TextStyle(
              fontSize: thermal ? 7 : 10,
              color: color,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        _amountRow(
          isUrdu ? 'پچھلا بقایا' : 'Previous balance',
          invoice.previousBalancePaisa,
          currency,
          thermal,
          isUrdu,
        ),
        _amountRow(
          isUrdu ? 'موجودہ بل' : 'Current bill',
          invoice.khataCurrentBillPaisa ?? invoice.totalPaisa,
          currency,
          thermal,
          isUrdu,
        ),
        _amountRow(
          isUrdu ? 'ادا شدہ رقم' : 'Amount paid',
          invoice.paidPaisa,
          currency,
          thermal,
          isUrdu,
        ),
        pw.Divider(color: color, height: 8),
        _amountRow(
          isUrdu ? 'باقی ادھار' : 'Remaining receivable',
          invoice.remainingReceivablePaisa,
          currency,
          thermal,
          isUrdu,
          bold: true,
          color: color,
        ),
      ],
    ),
  );

  pw.Widget _amountRow(
    String label,
    int amount,
    String currency,
    bool thermal,
    bool isUrdu, {
    bool bold = false,
    PdfColor? color,
  }) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(vertical: thermal ? 1 : 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Expanded(
          child: pw.Directionality(
            textDirection: isUrdu ? pw.TextDirection.rtl : pw.TextDirection.ltr,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: thermal ? 6.5 : 9,
                color: color,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ),
        pw.SizedBox(width: 5),
        pw.Text(
          _money(amount, currency, isUrdu: isUrdu),
          textAlign: pw.TextAlign.right,
          style: pw.TextStyle(
            fontSize: thermal ? 6.5 : 9,
            color: color,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      ],
    ),
  );

  pw.Widget _stamp({
    required LocalBusinessProfileData profile,
    required pw.MemoryImage? stampImage,
    required InvoicePdfDocument invoice,
    required String? city,
    required String? phone,
    required String status,
    required PdfColor color,
    required bool thermal,
    required bool isUrdu,
  }) {
    final location = [
      if (city != null && city.trim().isNotEmpty) city.trim(),
      if (phone != null && phone.trim().isNotEmpty) phone.trim(),
    ].join(' | ');
    return pw.Transform.rotate(
      angle: -0.035,
      child: pw.Container(
        constraints: pw.BoxConstraints(maxWidth: thermal ? 220 : 280),
        padding: pw.EdgeInsets.symmetric(
          horizontal: thermal ? 8 : 14,
          vertical: thermal ? 6 : 10,
        ),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: color, width: 1.8),
          borderRadius: pw.BorderRadius.circular(7),
        ),
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            if (stampImage != null)
              pw.Image(
                stampImage,
                width: thermal ? 32 : 48,
                height: thermal ? 32 : 48,
                fit: pw.BoxFit.contain,
              ),
            pw.Text(
              profile.name.toUpperCase(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                color: color,
                fontSize: thermal ? 7 : 9,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              '${invoice.customerAccountCode} · ${_dateTime(invoice.issuedAt)}',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(color: color, fontSize: thermal ? 5 : 7),
            ),
            if (location.isNotEmpty)
              pw.Text(
                location,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(color: color, fontSize: thermal ? 5 : 7),
              ),
            pw.Container(
              margin: const pw.EdgeInsets.symmetric(vertical: 4),
              height: 0.7,
              color: color,
            ),
            pw.Directionality(
              textDirection: isUrdu
                  ? pw.TextDirection.rtl
                  : pw.TextDirection.ltr,
              child: pw.Text(
                status,
                style: pw.TextStyle(
                  color: color,
                  fontSize: thermal ? 6 : 8,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: isUrdu ? 0 : 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Map<String, dynamic> _profileDetails(
    LocalBusinessProfileData profile,
  ) {
    final decoded = jsonDecode(profile.preferencesJson);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  static String _money(int paisa, String currency, {bool isUrdu = false}) {
    final absolute = paisa.abs();
    final sign = paisa < 0 ? '-' : '';
    final label =
        isUrdu && (currency.isEmpty || currency.toUpperCase() == 'PKR')
        ? 'روپے'
        : currency.trim();
    final prefix = label.isEmpty ? '' : '$label ';
    return '$sign$prefix${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  static String _quantity(int micros) {
    final fixed = (micros / quantityScale).toStringAsFixed(6);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String _dateTime(DateTime date) {
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

int _roundMoney(int quantityMicros, int ratePaisa) =>
    ((BigInt.from(quantityMicros) * BigInt.from(ratePaisa) +
                BigInt.from(quantityScale ~/ 2)) ~/
            BigInt.from(quantityScale))
        .toInt();
