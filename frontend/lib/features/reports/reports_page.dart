import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/config/currency.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/galla_closing_card.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/pdf_actions.dart';
import '../products/stock_insights.dart';
import '../sales/invoice_return_dialog.dart';
import '../sales/sales_repository.dart';
import '../settings/business_profile_repository.dart';
import 'daily_closing.dart';

/// All Bills & Reports: live true profit, the nightly galla closing and every
/// posted bill with a 1-tap Return / Exchange action.
class ReportsPage extends ConsumerWidget {
  const ReportsPage({required this.isUrdu, this.onOpenSettings, super.key});
  final bool isUrdu;
  final VoidCallback? onOpenSettings;

  String t(String en, String ur) => isUrdu ? ur : en;

  String _moneyFor(String? currencyCode, int paisa) =>
      formatShopMoney(paisa, currencyCode, isUrdu ? 'ur' : 'en');

  String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-${local.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final closing =
        ref.watch(dailyClosingProvider).value ??
        DailyClosing.emptyFor(DateUtils.dateOnly(DateTime.now()));
    final insights =
        ref.watch(stockInsightsProvider).value ?? StockInsightsData.empty;
    final invoices =
        ref.watch(salesInvoicesPageProvider(50)).value ??
        const <SalesInvoice>[];
    final profile = ref.watch(activeBusinessProfileProvider).value;
    final currencyCode = profile?.currencyCode;
    String money(int paisa) => _moneyFor(currencyCode, paisa);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: t('Reports & Settings', 'رپورٹس اور ترتیبات'),
                subtitle: t(
                  'True profit, daily cash closing and every posted bill.',
                  'اصل منافع، روزانہ نقد بند اور ہر جاری شدہ بل۔',
                ),
                action: FilledButton.icon(
                  onPressed: profile == null
                      ? null
                      : () => _printClosing(context, profile, closing),
                  icon: const Icon(Icons.print_outlined),
                  label: Text(t('Closing PDF', 'کلوزنگ پی ڈی ایف')),
                ),
              ),
              if (onOpenSettings != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: Text(t('Open Settings', 'ترتیبات کھولیں')),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final profitToday = _ProfitBadge(
                    label: t('True Net Profit · Today', 'اصل منافع · آج'),
                    paisa: insights.profit.todayPaisa,
                    expensesPaisa: insights.profit.expensesTodayPaisa,
                    money: money,
                    isUrdu: isUrdu,
                  );
                  final profitMonth = _ProfitBadge(
                    label: t('True Net Profit · Month', 'اصل منافع · مہینہ'),
                    paisa: insights.profit.monthPaisa,
                    expensesPaisa: insights.profit.expensesMonthPaisa,
                    money: money,
                    isUrdu: isUrdu,
                  );
                  if (constraints.maxWidth < 720) {
                    return Column(
                      children: [
                        profitToday,
                        const SizedBox(height: 12),
                        profitMonth,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: profitToday),
                      const SizedBox(width: 16),
                      Expanded(child: profitMonth),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              GallaClosingCard(
                closing: closing,
                money: money,
                isUrdu: isUrdu,
                onPrint: profile == null
                    ? null
                    : () => _printClosing(context, profile, closing),
              ),
              const SizedBox(height: 24),
              Text(
                t('Posted bills', 'جاری شدہ بل'),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (invoices.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      t('No bills yet.', 'ابھی کوئی بل نہیں۔'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                for (final invoice in invoices)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(invoice.number),
                        subtitle: Text(
                          '${money(invoice.totalPaisa)} · '
                          '${_date(invoice.invoicedAt)}',
                        ),
                        trailing: TextButton.icon(
                          onPressed: () => showInvoiceReturnDialog(
                            context,
                            ref,
                            invoice,
                            isUrdu,
                          ),
                          icon: const Icon(Icons.assignment_return_outlined),
                          label: Text(t('Return / Exchange', 'واپسی / تبدیلی')),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _printClosing(
    BuildContext context,
    LocalBusinessProfileData profile,
    DailyClosing closing,
  ) async {
    try {
      final bytes = await const DailyClosingPdfService().generate(
        profile,
        closing,
        isUrdu: isUrdu,
      );
      if (!context.mounted) return;
      await printOrSharePdf(
        context,
        bytes: bytes,
        filename:
            'galla-closing-${closing.day.year}-'
            '${closing.day.month.toString().padLeft(2, '0')}-'
            '${closing.day.day.toString().padLeft(2, '0')}.pdf',
        isUrdu: isUrdu,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Closing PDF could not be made.',
                'کلوزنگ پی ڈی ایف نہیں بن سکی۔',
              ),
            ),
          ),
        );
      }
    }
  }
}

class _ProfitBadge extends StatelessWidget {
  const _ProfitBadge({
    required this.label,
    required this.paisa,
    required this.expensesPaisa,
    required this.money,
    required this.isUrdu,
  });

  final String label;
  final int paisa;
  final int expensesPaisa;
  final String Function(int paisa) money;
  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    final positive = paisa >= 0;
    final color = positive ? AppTheme.emerald : AppTheme.crimson;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: const Color(0xFFB6C2D4)),
            ),
            const SizedBox(height: 6),
            Text(
              money(paisa),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${isUrdu ? 'اخراجات' : 'Expenses'}: ${money(expensesPaisa)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
