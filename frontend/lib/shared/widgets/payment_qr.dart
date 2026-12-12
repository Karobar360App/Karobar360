import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../../core/theme/app_theme.dart';

/// Reads the saved payment QR / RAAST / till value from profile preferences.
String paymentQrValueFromPreferences(String? preferencesJson) {
  if (preferencesJson == null || preferencesJson.trim().isEmpty) return '';
  try {
    final decoded = jsonDecode(preferencesJson);
    if (decoded is! Map) return '';
    final value = decoded['paymentQrValue'];
    return value is String ? value.trim() : '';
  } catch (_) {
    return '';
  }
}

/// Returns a copy of [preferencesJson] with the payment QR value replaced.
String preferencesWithPaymentQr(String preferencesJson, String value) {
  Map<String, dynamic> preferences = <String, dynamic>{};
  try {
    final decoded = jsonDecode(preferencesJson);
    if (decoded is Map<String, dynamic>) {
      preferences = Map<String, dynamic>.from(decoded);
    }
  } catch (_) {
    preferences = <String, dynamic>{};
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    preferences.remove('paymentQrValue');
  } else {
    preferences['paymentQrValue'] = trimmed;
  }
  return jsonEncode(preferences);
}

/// A scannable payment QR built from the `qr` package matrix.
class PaymentQrView extends StatelessWidget {
  const PaymentQrView({
    required this.data,
    this.size = 96,
    this.foreground = AppTheme.obsidian,
    super.key,
  });

  final String data;
  final double size;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    if (data.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: CustomPaint(
        size: Size.square(size),
        painter: _QrPainter(data: data, color: foreground),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter({required this.data, required this.color});

  final String data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.L,
    );
    final image = QrImage(qrCode);
    final modules = image.moduleCount;
    if (modules <= 0) return;
    final cell = size.width / modules;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (var row = 0; row < modules; row++) {
      for (var column = 0; column < modules; column++) {
        if (!image.isDark(row, column)) continue;
        canvas.drawRect(
          Rect.fromLTWH(column * cell, row * cell, cell + 0.5, cell + 0.5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.color != color;
}

/// Compact "Scan to Pay" badge for the POS counter.
class ScanToPayBadge extends StatelessWidget {
  const ScanToPayBadge({
    required this.value,
    required this.isUrdu,
    super.key,
  });

  final String value;
  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.slateSunken,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PaymentQrView(data: value, size: 64),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isUrdu ? 'ادائیگی کے لیے اسکین کریں' : 'Scan to Pay',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
