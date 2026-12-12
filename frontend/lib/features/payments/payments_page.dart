import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/theme/app_theme.dart';
import '../customers/customer_repository.dart';
import '../products/product_repository.dart';
import '../../shared/widgets/galla_closing_card.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/pdf_actions.dart';
import '../reports/daily_closing.dart';
import '../../core/config/currency.dart';
import '../../shared/widgets/quick_amount_chips.dart';
import '../settings/business_profile_repository.dart';
import 'financial_page.dart';
import 'financial_repository.dart';
import 'shop_expenses.dart';

/// Payments In page: payments received, shop expenses and daily cash closing.
class PaymentsPage extends ConsumerStatefulWidget {
  const PaymentsPage({required this.isUrdu, super.key});

  final bool isUrdu;

  @override
  ConsumerState<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends ConsumerState<PaymentsPage> {
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String _category = shopExpenseCategories.first;
  bool _savingExpense = false;

  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  String? _currencyCode;
  String _money(int paisa) =>
      formatShopMoney(paisa, _currencyCode, isUrdu ? 'ur' : 'en');

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _addExpense() async {
    final amount = parseScaled(_amount.text, scaleDigits: 2);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('Enter a valid expense amount.', 'درست خرچ رقم درج کریں۔'),
          ),
        ),
      );
      return;
    }
    setState(() => _savingExpense = true);
    try {
      await ref
          .read(shopExpenseRepositoryProvider)
          .record(category: _category, amountPaisa: amount, notes: _notes.text);
      if (!mounted) return;
      setState(() {
        _amount.clear();
        _notes.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'Expense saved and deducted from profit.',
              'خرچ محفوظ ہو گیا اور منافع سے کم ہو گیا۔',
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _savingExpense = false);
    }
  }

  Future<void> _printClosing(DailyClosing closing) async {
    final profile = ref.read(activeBusinessProfileProvider).value;
    if (profile == null) return;
    try {
      final bytes = await const DailyClosingPdfService().generate(
        profile,
        closing,
        isUrdu: isUrdu,
      );
      if (!mounted) return;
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
      if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final entries = ref.watch(financialEntriesProvider);
    final balances =
        ref.watch(customerBalancesProvider).value ?? const <String, int>{};
    final closing =
        ref.watch(dailyClosingProvider).value ??
        DailyClosing.emptyFor(DateUtils.dateOnly(DateTime.now()));
    final expenses =
        ref.watch(shopExpensesProvider).value ?? const <ShopExpense>[];
    _currencyCode = ref
        .watch(activeBusinessProfileProvider)
        .value
        ?.currencyCode;
    final expensesToday = expenses
        .where(
          (expense) =>
              DateUtils.isSameDay(expense.occurredAt.toLocal(), DateTime.now()),
        )
        .toList();
    return FutureBuilder<(List<Customer>, List<Supplier>)>(
      future: Future.wait([
        db.select(db.customers).get(),
        db.select(db.suppliers).get(),
      ]).then((v) => (v[0] as List<Customer>, v[1] as List<Supplier>)),
      builder: (context, parties) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: PageHeader(
              title: t('Payments In', 'وصولی'),
              subtitle: t(
                'Record payments received, shop expenses and daily cash closing.',
                'گاہک سے وصولی، روزانہ خرچ اور رات کا گلا درج کریں۔',
              ),
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    onPressed: parties.hasData
                        ? () => showPaymentDialog(
                            context,
                            ref,
                            parties.data!,
                            'customer',
                            isUrdu: isUrdu,
                          )
                        : null,
                    icon: const Icon(Icons.call_received),
                    label: Text(t('+ Record Payment', '+ ادائیگی درج کریں')),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    tooltip: t('More payment actions', 'مزید ادائیگی کے کام'),
                    onSelected: (value) {
                      if (!parties.hasData) return;
                      if (value == 'supplier') {
                        showPaymentDialog(
                          context,
                          ref,
                          parties.data!,
                          'supplier',
                          isUrdu: isUrdu,
                        );
                      } else if (value == 'opening') {
                        showOpeningBalanceDialog(
                          context,
                          ref,
                          parties.data!,
                          isUrdu: isUrdu,
                        );
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: Text(
                                  t(
                                    'Cashbook, ledger & expenses',
                                    'نقد کتاب، کھاتہ اور خرچ',
                                  ),
                                ),
                              ),
                              body: FinancialPage(
                                isUrdu: isUrdu,
                                initialTab: 2,
                                singleTab: true,
                              ),
                            ),
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'supplier',
                        child: Text(t('Pay supplier', 'سپلائر کو ادائیگی')),
                      ),
                      PopupMenuItem(
                        value: 'opening',
                        child: Text(
                          t('Record opening balance', 'ابتدائی بقایا درج کریں'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'books',
                        child: Text(
                          t(
                            'Cashbook, ledger & expenses',
                            'نقد کتاب، کھاتہ اور خرچ',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GallaClosingCard(
                        closing: closing,
                        money: _money,
                        isUrdu: isUrdu,
                        onPrint: () => _printClosing(closing),
                      ),
                      const SizedBox(height: 16),
                      _expensesCard(expensesToday, expenses),
                      const SizedBox(height: 20),
                      Text(
                        t('Payment entries', 'لین دین'),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      ...entries.when(
                        data: (rows) => [
                          if (rows.isEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  t(
                                    'No payment entries yet',
                                    'ابھی کوئی لین دین نہیں',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          for (final row in rows.take(50))
                            Builder(
                              builder: (context) {
                                final customer = parties.data?.$1
                                    .where((item) => item.id == row.partyId)
                                    .firstOrNull;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: paymentEntryTile(
                                    context,
                                    ref,
                                    row,
                                    isUrdu,
                                    partyName: customer?.shopName,
                                    partyPhone: customer?.phone,
                                    balancePaisa: customer == null
                                        ? 0
                                        : balances[customer.id] ?? 0,
                                  ),
                                );
                              },
                            ),
                        ],
                        error: (error, _) => [
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              t(
                                'Information could not be loaded. Please try again.',
                                'معلومات لوڈ نہیں ہو سکیں۔ دوبارہ کوشش کریں۔',
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                        loading: () => const [
                          Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expensesCard(List<ShopExpense> today, List<ShopExpense> all) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t(
                      'Shop Expenses (Rozana Kharcha)',
                      'دکان کے اخراجات (روزانہ خرچ)',
                    ),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  _money(
                    today.fold<int>(0, (sum, row) => sum + row.amountPaisa),
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.crimson,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<String>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: t('Type', 'قسم'),
                    ),
                    items: [
                      for (final category in shopExpenseCategories)
                        DropdownMenuItem(
                          value: category,
                          child: Text(category),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _category = value ?? 'Other'),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: t(
                        'Amount (${currencySymbol(_currencyCode)})',
                        'رقم (روپے)',
                      ),
                    ),
                    onSubmitted: (_) => _addExpense(),
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: TextField(
                    controller: _notes,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: t('Note (optional)', 'نوٹ (اختیاری)'),
                    ),
                    onSubmitted: (_) => _addExpense(),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _savingExpense ? null : _addExpense,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(t('Add Expense', 'خرچ شامل کریں')),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: QuickAmountChips(
                controller: _amount,
                language: isUrdu ? 'ur' : 'en',
                currencyCode: _currencyCode,
              ),
            ),
            if (all.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
              for (final expense in all.take(8))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            expense.category,
                            if (expense.notes?.trim().isNotEmpty ?? false)
                              expense.notes!.trim(),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        _money(expense.amountPaisa),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.crimson,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
