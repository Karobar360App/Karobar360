import 'package:flutter/material.dart';

import '../../core/config/currency.dart';

/// One-tap amount chips for payment fields: `Exact`, `+100`, `+500`,
/// `+1000`, `+5000`, labelled with the active currency symbol so the
/// shopkeeper rarely needs to type a number.
class QuickAmountChips extends StatelessWidget {
  const QuickAmountChips({
    required this.controller,
    required this.language,
    this.currencyCode,
    this.exactPaisa,
    super.key,
  });

  final TextEditingController controller;
  final String language;
  final String? currencyCode;

  /// When set, the `Exact` chip fills this amount (the full balance due).
  final int? exactPaisa;

  String get _symbol => currencySymbol(currencyCode);

  String _t(String en, String ur, String hi) => language == 'ur'
      ? ur
      : language == 'hi'
      ? hi
      : en;

  int _currentPaisa() {
    final text = controller.text.trim().replaceAll(',', '');
    if (text.isEmpty) return 0;
    final whole = int.tryParse(text.split('.').first);
    if (whole == null) return 0;
    final parts = text.split('.');
    final fraction = parts.length > 1
        ? int.tryParse(parts[1].padRight(2, '0').substring(0, 2)) ?? 0
        : 0;
    return whole * 100 + fraction;
  }

  void _setAmount(int paisa) {
    controller.text = formatMoneyValue(paisa);
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: controller.text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exact = exactPaisa;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (exact != null && exact > 0)
          ActionChip(
            avatar: const Icon(Icons.check_circle_outline, size: 16),
            label: Text(
              '${_t('Exact', 'پوری رقم', 'पूरी राशि')} · '
              '$_symbol ${formatMoneyValue(exact)}',
            ),
            onPressed: () => _setAmount(exact),
          ),
        for (final amount in const [100, 500, 1000, 5000])
          ActionChip(
            label: Text('+$_symbol ${amount.toString()}'),
            onPressed: () => _setAmount(_currentPaisa() + amount * 100),
          ),
      ],
    );
  }
}
