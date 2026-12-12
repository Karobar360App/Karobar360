import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

/// One shared 1-tap Print / Share flow for every stamped PDF: cash bills,
/// udhaar invoices, Wasooli receipts and khata statements.
Future<bool> printOrSharePdf(
  BuildContext context, {
  required Uint8List bytes,
  required String filename,
  bool isUrdu = false,
}) async {
  final action = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(
        isUrdu ? 'پی ڈی ایف پرنٹ یا شیئر کریں' : 'Print or share PDF',
      ),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(isUrdu ? 'پرنٹ کریں' : 'Print'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(isUrdu ? 'شیئر کریں' : 'Share'),
        ),
      ],
    ),
  );
  if (action == null) return false;
  if (action) {
    return Printing.layoutPdf(name: filename, onLayout: (_) async => bytes);
  }
  return Printing.sharePdf(bytes: bytes, filename: filename);
}
