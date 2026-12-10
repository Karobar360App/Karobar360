import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/sales/invoice_pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generates an offline PDF with the bundled Urdu font', () async {
    final now = DateTime.utc(2026, 12, 10);
    final profile = LocalBusinessProfileData(
      id: 'test',
      businessId: 'local-test',
      name: 'Saeed Traders',
      address: 'Main Market',
      brandColorArgb: 0xff047857,
      currencyCode: 'PKR',
      timezone: 'Asia/Karachi',
      language: 'ur',
      preferencesJson: jsonEncode({
        'nameUrdu': 'سعید ٹریڈرز',
        'tagline': 'Quality goods',
        'phone': '03000000000',
        'city': 'Lahore',
      }),
      onboardingComplete: true,
      createdAt: now,
      updatedAt: now,
    );
    final invoice = InvoicePdfDocument(
      title: 'VIP INVOICE',
      number: 'SI-0001',
      issuedAt: now,
      customerName: 'City Store',
      customerPhone: '03000000001',
      lines: const [
        InvoicePdfLine(
          productName: 'Rice',
          quantityMicros: 2000000,
          unitName: 'Bag',
          ratePaisa: 12000,
          customTag: 'Warranty',
          customFields: {'IMEI / Serial': 'SN-12345'},
        ),
      ],
      subtotalPaisa: 24000,
      discountPaisa: 0,
      totalPaisa: 24000,
      paidPaisa: 5000,
      previousBalancePaisa: 10000,
      remainingReceivablePaisa: 29000,
    );

    final bytes = await const InvoicePdfService().generate(profile, invoice);
    final thermalBytes = await const InvoicePdfService().generate(
      profile,
      invoice,
      thermal: true,
    );

    expect(
      invoice.lines.single.description,
      'Rice\nWarranty\nIMEI / Serial: SN-12345',
    );
    expect(utf8.decode(bytes.take(5).toList()), '%PDF-');
    expect(bytes.length, greaterThan(1000));
    expect(utf8.decode(thermalBytes.take(5).toList()), '%PDF-');
  });
}
