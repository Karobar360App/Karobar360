import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../features/reports/daily_closing.dart';

/// 1-tap daily cash closing: opening cash + cash sales + payments received - expenses.
class GallaClosingCard extends StatelessWidget {
  const GallaClosingCard({
    required this.closing,
    required this.money,
    required this.isUrdu,
    this.onPrint,
    super.key,
  });

  final DailyClosing closing;
  final String Function(int paisa) money;
  final bool isUrdu;
  final VoidCallback? onPrint;

  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, int paisa, {bool negative = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            '${negative ? '− ' : ''}${money(paisa)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.lock_clock_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('Daily Cash Closing', 'روزانہ نقد بند'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${closing.day.day.toString().padLeft(2, '0')}-'
                  '${closing.day.month.toString().padLeft(2, '0')}-'
                  '${closing.day.year}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 10),
            row(t('Opening Cash', 'ابتدائی نقد'), closing.openingCashPaisa),
            row(
              t("Today's Cash Sales", 'آج کی نقد فروخت'),
              closing.cashSalesPaisa,
            ),
            row(
              t("Today's Payment Received", 'آج کی وصولی'),
              closing.wasooliPaisa,
            ),
            row(
              t("Today's Expenses", 'آج کے اخراجات'),
              closing.expensesPaisa,
              negative: true,
            ),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    t('Expected Cash in Drawer', 'دراز میں متوقع نقد'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  money(closing.expectedCashPaisa),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: closing.expectedCashPaisa >= 0
                        ? AppTheme.emerald
                        : AppTheme.crimson,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(
                onPressed: onPrint,
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: Text(
                  t('1-Tap Stamped Closing PDF', 'ایک ٹیپ مہر والی پی ڈی ایف'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
