import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/local_database.dart';
import '../../features/sales/invoice_pdf_service.dart';

class ReminderLauncherService {
  const ReminderLauncherService();

  static String _cleanPhone(String phone) =>
      phone.replaceAll(RegExp(r'[^0-9+]'), '');

  static Future<void> launchPhoneCall(BuildContext context, String phone) async {
    final cleaned = _cleanPhone(phone);
    if (cleaned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Localizations.localeOf(context).languageCode == 'ur'
                ? 'فون نمبر محفوظ نہیں'
                : 'No phone number saved',
          ),
        ),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              Localizations.localeOf(context).languageCode == 'ur'
                  ? 'کال ایپ نہیں کھل سکی۔'
                  : 'Could not open dialer.',
            ),
          ),
        );
      }
    }
  }

  static String buildActiveUdhaarReminderScript({
    required String customerName,
    required String accountCode,
    required int totalBalancePaisa,
    required List<({String invoiceNumber, int amountPaisa, DateTime? dueDate})>
    unpaidInvoices,
    required String businessName,
    required bool isUrdu,
  }) {
    final total = (totalBalancePaisa / 100).toStringAsFixed(2);
    final buf = StringBuffer();
    if (isUrdu) {
      buf.writeln('السلام علیکم $customerName صاحب،');
      buf.writeln('$businessName کی طرف سے بقایا بل کی یاد دہانی۔');
      buf.writeln('اکاؤنٹ کوڈ: $accountCode');
      buf.writeln('کل بقایا: Rs. $total');
      if (unpaidInvoices.isNotEmpty) {
        buf.writeln('غیر ادا شدہ انوائسز:');
        for (final inv in unpaidInvoices) {
          final amt = (inv.amountPaisa / 100).toStringAsFixed(2);
          final due = inv.dueDate == null
              ? ''
              : ' (آخری تاریخ: ${inv.dueDate!.day}/${inv.dueDate!.month}/${inv.dueDate!.year})';
          buf.writeln('• ${inv.invoiceNumber}: Rs. $amt$due');
        }
      }
      buf.writeln('برائے مہربانی بقایا ادا کریں۔ شکریہ۔ $businessName');
    } else {
      buf.writeln('Hello $customerName,');
      buf.writeln('Reminder from $businessName for your outstanding dues.');
      buf.writeln('Account Code: $accountCode');
      buf.writeln('Total Outstanding: Rs. $total');
      if (unpaidInvoices.isNotEmpty) {
        buf.writeln('Unpaid invoices:');
        for (final inv in unpaidInvoices) {
          final amt = (inv.amountPaisa / 100).toStringAsFixed(2);
          final due = inv.dueDate == null
              ? ''
              : ' (Due: ${inv.dueDate!.day}/${inv.dueDate!.month}/${inv.dueDate!.year})';
          buf.writeln('• ${inv.invoiceNumber}: Rs. $amt$due');
        }
      }
      buf.writeln('Please clear your dues. Thank you. $businessName');
    }
    return buf.toString();
  }

  static Future<void> showReminderActionSheet(
    BuildContext context, {
    required String name,
    required String? phone,
    required String accountCode,
    required int totalBalancePaisa,
    required List<({String invoiceNumber, int amountPaisa, DateTime? dueDate})>
    unpaidInvoices,
    required String businessName,
    required bool isUrdu,
    required InvoicePdfService pdfService,
    required LocalBusinessProfileData profile,
  }) async {
    final script = buildActiveUdhaarReminderScript(
      customerName: name,
      accountCode: accountCode,
      totalBalancePaisa: totalBalancePaisa,
      unpaidInvoices: unpaidInvoices,
      businessName: businessName,
      isUrdu: isUrdu,
    );
    final controller = TextEditingController(text: script);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isUrdu ? 'یاد دہانی پیش نظارہ' : 'Reminder preview',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                maxLines: 8,
                decoration: const InputDecoration(border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.send_to_mobile),
                    label: Text(
                      isUrdu
                          ? 'بقایا بل پی ڈی ایف اور میسج بھیجیں'
                          : 'Send Script + Active Unpaid PDF (WhatsApp / Share)',
                    ),
                    onPressed: () async {
                      final dir = Directory.systemTemp;
                      final file = File(
                        '${dir.path}/active_dues_${accountCode}.pdf',
                      );
                      final bytes = await pdfService.generateActiveDuesStatementPdf(
                        profile,
                        customerName: name,
                        accountCode: accountCode,
                        phone: phone,
                        unpaidInvoices: unpaidInvoices,
                        totalBalancePaisa: totalBalancePaisa,
                        isUrdu: isUrdu,
                      );
                      await file.writeAsBytes(bytes);
                      await Share.shareXFiles(
                        [XFile(file.path)],
                        text: controller.text,
                      );
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat),
                    label: Text(isUrdu ? 'واٹس ایپ چیٹ' : 'Open WhatsApp Chat'),
                    onPressed: () async {
                      final num = (phone ?? '').replaceAll(RegExp(r'\D'), '');
                      if (num.isEmpty) return;
                      var n = num;
                      if (n.startsWith('0')) n = '92${n.substring(1)}';
                      final uri = Uri.https('wa.me', '/$n', {
                        'text': controller.text,
                      });
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.sms),
                    label: Text(isUrdu ? 'ایس ایم ایس' : 'Send SMS'),
                    onPressed: () async {
                      final uri = Uri(
                        scheme: 'sms',
                        path: phone ?? '',
                        queryParameters: {'body': controller.text},
                      );
                      await launchUrl(uri);
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.call),
                    label: Text(isUrdu ? 'ابھی کال کریں' : 'Call Now'),
                    onPressed: () => launchPhoneCall(context, phone ?? ''),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }
}


