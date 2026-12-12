import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/business/business_type.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/security/access_mode.dart';
import '../../core/config/currency.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/business_identity_widgets.dart';
import '../../shared/widgets/daily_barkat_ayah_card.dart';
import '../customers/customer_repository.dart';
import '../payments/financial_page.dart';
import '../payments/financial_repository.dart';
import '../products/product_repository.dart';
import '../products/products_page.dart';
import '../products/stock_insights.dart';
import '../purchases/purchase_repository.dart';
import '../sales/sales_page.dart';
import '../suppliers/supplier_repository.dart';
import '../sales/sales_repository.dart';

/// Total open customer udhaar (only positive balances count).
final _receivablePaisaProvider = StreamProvider<int>((ref) {
  final database = ref.watch(localDatabaseProvider);
  return database.select(database.customerLedgerEntries).watch().map((rows) {
    final balances = <String, int>{};
    for (final row in rows) {
      balances.update(
        row.customerId,
        (balance) => balance + row.receivableDeltaPaisa,
        ifAbsent: () => row.receivableDeltaPaisa,
      );
    }
    return balances.values.fold<int>(
      0,
      (total, balance) => total + (balance > 0 ? balance : 0),
    );
  });
});

/// Customers with the largest open udhaar, highest first.
final _topUdhaarProvider = StreamProvider<List<_UdhaarCustomer>>((ref) {
  final database = ref.watch(localDatabaseProvider);
  const query = '''
    SELECT c.id AS customer_id, c.shop_name AS shop_name, c.phone AS phone,
           SUM(e.receivable_delta_paisa) AS balance
    FROM customers c
    JOIN customer_ledger_entries e ON e.customer_id = c.id
    GROUP BY c.id
    HAVING SUM(e.receivable_delta_paisa) > 0
    ORDER BY balance DESC
    LIMIT 5
  ''';
  return database
      .customSelect(
        query,
        readsFrom: {database.customers, database.customerLedgerEntries},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            _UdhaarCustomer(
              id: row.read<String>('customer_id'),
              name: row.read<String>('shop_name'),
              phone: row.readNullable<String>('phone'),
              balancePaisa: row.read<int>('balance'),
            ),
        ],
      );
});

class _UdhaarCustomer {
  const _UdhaarCustomer({
    required this.id,
    required this.name,
    required this.phone,
    required this.balancePaisa,
  });

  final String id;
  final String name;
  final String? phone;
  final int balancePaisa;
}

class _DaySales {
  const _DaySales({
    required this.day,
    required this.cash,
    required this.udhaar,
    required this.wasooli,
  });

  final DateTime day;
  final int cash;
  final int udhaar;
  final int wasooli;
}

/// Executive Shop Command Center.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({
    required this.isUrdu,
    required this.profile,
    required this.onOpenQuickCash,
    required this.onOpenCreditSale,
    required this.onOpenStock,
    required this.onOpenLowStock,
    super.key,
  });

  final bool isUrdu;
  final LocalBusinessProfileData profile;
  final VoidCallback onOpenQuickCash;
  final VoidCallback onOpenCreditSale;
  final VoidCallback onOpenStock;
  final VoidCallback onOpenLowStock;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _maskMoney = false;
  bool _showAyah = true;
  bool _quickStartDismissed = false;
  bool _seedingSample = false;

  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  String get _businessName {
    final details = businessProfileDetails(widget.profile);
    if (isUrdu && details['nameUrdu'] is String) {
      final urduName = (details['nameUrdu'] as String).trim();
      if (urduName.isNotEmpty) return urduName;
    }
    return widget.profile.name;
  }

  String get _businessPhone {
    final details = businessProfileDetails(widget.profile);
    return details['phone'] is String
        ? (details['phone'] as String).trim()
        : '';
  }

  String _money(int paisa) {
    if (_maskMoney) return '••••••';
    return formatShopMoney(
      paisa,
      widget.profile.currencyCode,
      isUrdu ? 'ur' : 'en',
    );
  }

  String _shortMoney(int paisa) {
    if (_maskMoney) return '••••';
    final rupees = paisa / 100;
    if (rupees >= 100000) {
      return '${(rupees / 100000).toStringAsFixed(1)}${isUrdu ? ' لاکھ' : 'L'}';
    }
    if (rupees >= 1000) {
      return '${(rupees / 1000).toStringAsFixed(1)}${isUrdu ? ' ہزار' : 'k'}';
    }
    return rupees.toStringAsFixed(0);
  }

  // Open instantly. Lists come from the already-watched providers on this
  // page, so no database wait happens before the dialog appears.
  void _openWasooli() {
    final customers =
        ref.read(customersProvider).asData?.value ?? const <Customer>[];
    final suppliers =
        ref.read(suppliersProvider).asData?.value ?? const <Supplier>[];
    showPaymentDialog(
      context,
      ref,
      (customers, suppliers),
      'customer',
      isUrdu: isUrdu,
    );
  }

  Future<void> _trySampleStore() async {
    if (_seedingSample) return;
    setState(() => _seedingSample = true);
    try {
      final preset = businessTypeFromPreferences(
        widget.profile.preferencesJson,
      );
      final inserted = await ref
          .read(productRepositoryProvider)
          .seedStarterProducts(preset.starters);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              '$inserted sample items added. Tap POS Counter to try a bill.',
              'نمونہ آئٹم شامل ہو گئے۔ بل کے لیے POS Counter دبائیں۔',
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Sample store could not be loaded.',
                'نمونہ دکان نہیں کھل سکی۔',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _seedingSample = false);
    }
  }

  Future<void> _addProduct() async {
    final saved = await showAddProductDialog(context, isUrdu: isUrdu);
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('Product saved', 'سامان محفوظ ہو گیا'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(salesInvoicesProvider);
    final customers =
        ref.watch(customersProvider).asData?.value ?? const <Customer>[];
    final inventory =
        ref.watch(inventorySummaryProvider).asData?.value ??
        const <InventoryBalance>[];
    final entries =
        ref.watch(financialEntriesProvider).asData?.value ??
        const <FinancialEntry>[];
    final receivable = ref.watch(_receivablePaisaProvider).asData?.value ?? 0;
    final topUdhaar =
        ref.watch(_topUdhaarProvider).asData?.value ??
        const <_UdhaarCustomer>[];

    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final allInvoices = invoices.asData?.value ?? const <SalesInvoice>[];
    final todayInvoices = allInvoices
        .where((i) => DateUtils.isSameDay(i.invoicedAt.toLocal(), today))
        .toList();

    var cashToday = 0;
    var udhaarToday = 0;
    for (final invoice in todayInvoices) {
      final received = math.min(invoice.cashReceivedPaisa, invoice.totalPaisa);
      cashToday += received;
      if (invoice.totalPaisa > received) {
        udhaarToday += invoice.totalPaisa - received;
      }
    }
    final wasooliToday = entries
        .where(
          (entry) =>
              entry.kind == 'customer_payment' &&
              DateUtils.isSameDay(entry.occurredAt.toLocal(), today),
        )
        .fold<int>(0, (sum, entry) => sum + entry.amountPaisa);

    final lowStockItems = inventory
        .where(
          (row) =>
              row.product.isActive &&
              !row.product.isService &&
              row.quantityMicros <= row.product.minimumStockMicros,
        )
        .toList();
    final week = _weekSeries(allInvoices, entries, today);
    final customersById = {
      for (final customer in customers) customer.id: customer,
    };
    final recentInvoices = [...allInvoices]
      ..sort((a, b) => b.invoicedAt.compareTo(a.invoicedAt));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _topRow(today),
              if (allInvoices.isEmpty && !_quickStartDismissed) ...[
                const SizedBox(height: 20),
                _quickStartCard(),
              ],
              const SizedBox(height: 24),
              _sectionTitle(t('Instant actions', 'فوری کام')),
              const SizedBox(height: 14),
              _actionGrid(),
              const SizedBox(height: 24),
              _sectionTitle(t("Today's business", 'آج کا کاروبار')),
              const SizedBox(height: 14),
              RepaintBoundary(
                child: _kpiGrid(
                  cashToday: cashToday,
                  udhaarToday: udhaarToday,
                  wasooliToday: wasooliToday,
                  receivable: receivable,
                  lowStockCount: lowStockItems.length,
                ),
              ),
              const SizedBox(height: 24),
              _sectionTitle(t('Smart insights', 'سمارٹ بصیرت')),
              const SizedBox(height: 14),
              RepaintBoundary(child: _insightsStrip()),
              const SizedBox(height: 24),
              LayoutBuilder(
                builder: (context, constraints) {
                  final chart = RepaintBoundary(
                    child: _SalesChart(
                      days: week,
                      isUrdu: isUrdu,
                      maskMoney: _maskMoney,
                      money: _money,
                      shortMoney: _shortMoney,
                    ),
                  );
                  final sidePanel = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CashUdhaarRatio(
                        cashPaisa: cashToday,
                        udhaarPaisa: udhaarToday,
                        isUrdu: isUrdu,
                        masked: _maskMoney,
                        money: _money,
                      ),
                      const SizedBox(height: 20),
                      _TopUdhaarPanel(
                        customers: topUdhaar,
                        isUrdu: isUrdu,
                        businessName: _businessName,
                        money: _money,
                        onLaunch: _launch,
                      ),
                      const SizedBox(height: 20),
                      _RecentInvoicesPanel(
                        invoices: recentInvoices,
                        customersById: customersById,
                        isUrdu: isUrdu,
                        money: _money,
                        onPrint: (invoice) =>
                            printSalesInvoice(context, ref, invoice),
                      ),
                    ],
                  );
                  if (constraints.maxWidth < 1000) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [chart, const SizedBox(height: 20), sidePanel],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 7, child: chart),
                      const SizedBox(width: 20),
                      Expanded(flex: 4, child: sidePanel),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickStartCard() {
    Widget step(String label, VoidCallback onTap) => ListTile(
      key: Key('quick-start-$label'),
      leading: const Icon(Icons.arrow_forward, size: 18),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: onTap,
    );
    return Card(
      key: const Key('quick-start-card'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.rocket_launch_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('Quick Start', 'جلد آغاز'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('quick-start-dismiss'),
                  tooltip: t('Hide', 'چھپائیں'),
                  onPressed: () => setState(() => _quickStartDismissed = true),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            step(
              t('1. Add your first item', '1. اپنا پہلا آئٹم شامل کریں'),
              _addProduct,
            ),
            step(
              t('2. Create your first bill', '2. اپنا پہلا بل بنائیں'),
              widget.onOpenQuickCash,
            ),
            step(
              t('3. Record a credit/payment', '3. ادھار یا ادائیگی درج کریں'),
              _openWasooli,
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('try-sample-store'),
              onPressed: _seedingSample ? null : _trySampleStore,
              icon: _seedingSample
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.storefront_outlined, size: 18),
              label: Text(t('Try Sample Store', 'نمونہ دکان آزمائیں')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
  );

  Widget _topRow(DateTime today) {
    final identity = _IdentityCard(
      profile: widget.profile,
      isUrdu: isUrdu,
      name: _businessName,
      phone: _businessPhone,
      masked: _maskMoney,
      onToggleMask: () => setState(() => _maskMoney = !_maskMoney),
    );
    final calendar = _CalendarCard(
      day: today,
      isUrdu: isUrdu,
      expanded: _showAyah,
      onExpansionChanged: (value) => setState(() => _showAyah = value),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 980) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [identity, const SizedBox(height: 20), calendar],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 7, child: identity),
            const SizedBox(width: 20),
            Expanded(flex: 4, child: calendar),
          ],
        );
      },
    );
  }

  Widget _actionGrid() {
    final actions = <Widget>[
      _ActionCard(
        icon: Icons.point_of_sale_outlined,
        color: AppTheme.emerald,
        title: t('POS Counter', 'بصری پی او ایس کاؤنٹر'),
        subtitle: t('One tap cash sale and receipt', 'ایک ٹیپ میں نقد بل'),
        onTap: widget.onOpenQuickCash,
      ),
      _ActionCard(
        icon: Icons.request_quote_outlined,
        color: AppTheme.amber,
        title: t('Credit Sale', 'ادھار فروخت'),
        subtitle: t('Record udhaar on the khata', 'کھاتے میں ادھار درج کریں'),
        onTap: widget.onOpenCreditSale,
      ),
      _ActionCard(
        icon: Icons.payments_outlined,
        color: AppTheme.emerald,
        title: t('Payment Received', 'وصولی وصول کریں'),
        subtitle: t('Take a customer payment', 'گاہک سے رقم وصول کریں'),
        onTap: _openWasooli,
      ),
      _ActionCard(
        icon: Icons.inventory_2_outlined,
        color: const Color(0xff3B82F6),
        title: t('Add Stock', 'نیا سامان'),
        subtitle: t(
          'Add a product or check stock',
          'نیا آئٹم شامل یا اسٹاک دیکھیں',
        ),
        onTap: _addProduct,
        secondaryTooltip: t('Open stock', 'اسٹاک کھولیں'),
        onSecondary: widget.onOpenStock,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1100
            ? 4
            : constraints.maxWidth >= 620
            ? 2
            : 1;
        const spacing = 20.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final action in actions) SizedBox(width: width, child: action),
          ],
        );
      },
    );
  }

  Widget _kpiGrid({
    required int cashToday,
    required int udhaarToday,
    required int wasooliToday,
    required int receivable,
    required int lowStockCount,
  }) {
    final cards = <Widget>[
      _KpiCard(
        icon: Icons.point_of_sale_outlined,
        color: AppTheme.emerald,
        label: t("Today's Cash Sale", 'آج کی نقد فروخت'),
        value: cashToday,
        money: _money,
      ),
      _KpiCard(
        icon: Icons.request_quote_outlined,
        color: AppTheme.amber,
        label: t("Today's Udhaar Sale", 'آج کی ادھار فروخت'),
        value: udhaarToday,
        money: _money,
      ),
      _KpiCard(
        icon: Icons.call_received,
        color: AppTheme.emerald,
        label: t("Today's Payment Received", 'آج کی وصولی'),
        value: wasooliToday,
        money: _money,
      ),
      _KpiCard(
        icon: Icons.account_balance_wallet_outlined,
        color: AppTheme.crimson,
        label: t('Total Market Udhaar', 'کل مارکیٹ ادھار'),
        caption: t('Receivable', 'وصول کرنا ہے'),
        value: receivable,
        money: _money,
        footer: TextButton.icon(
          onPressed: widget.onOpenLowStock,
          icon: const Icon(Icons.warning_amber_rounded, size: 18),
          label: Text(
            isUrdu
                ? '$lowStockCount اشیاء کم ہیں'
                : 'Low stock: $lowStockCount items',
          ),
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 620
            ? 2
            : 1;
        const spacing = 24.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }

  /// Offline strip calculated from local sales history: run-out forecast,
  /// dead stock and true net profit (gross margin − expenses).
  Widget _insightsStrip() {
    final insights =
        ref.watch(stockInsightsProvider).value ?? StockInsightsData.empty;
    final runOut = insights.runOut;
    final dead = insights.deadStock;
    final expiring = insights.expiring;
    final profit = insights.profit;
    final cashier = ref.watch(cashierModeProvider);

    Widget heading(IconData icon, Color color, String label) => Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );

    Widget muted(String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: const Color(0xFF94A3B8)),
      ),
    );

    final runOutColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          Icons.speed_outlined,
          AppTheme.amber,
          t(
            'Run-out in 5 days (${runOut.length})',
            'پانچ دن میں ختم (${runOut.length})',
          ),
        ),
        if (runOut.isEmpty)
          muted(t('No fast run-out item.', 'کوئی شے جلدی ختم نہیں ہو رہی۔'))
        else
          for (final alert in runOut.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${alert.product.name} · '
                      '${alert.daysLeft.toStringAsFixed(1)} ${t('days', 'دن')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => showQuickRestock(
                      context,
                      ref,
                      alert.product,
                      alert.stockMicros,
                      isUrdu,
                    ),
                    child: Text(t('Restock', 'نیا مال')),
                  ),
                ],
              ),
            ),
      ],
    );

    final deadColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          Icons.inventory_2_outlined,
          AppTheme.crimson,
          t(
            'Dead stock · 45 days (${dead.length})',
            'بے حرکت اسٹاک · 45 دن (${dead.length})',
          ),
        ),
        if (dead.isEmpty)
          muted(t('Every item is moving.', 'ہر شے بک رہی ہے۔'))
        else
          for (final alert in dead.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${alert.product.name} · '
                '${formatScaled(alert.stockMicros, scaleDigits: 6)} '
                '${alert.product.baseUnit}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        if (expiring.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.event_busy_outlined,
                size: 16,
                color: AppTheme.crimson,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t(
                    'Expiring in 30 days (${expiring.length})',
                    'تیس دن میں ختم (${expiring.length})',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.crimson,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          for (final alert in expiring.take(2))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${alert.product.name} · '
                '${alert.daysLeft <= 0 ? t('expired', 'میعاد ختم') : '${alert.daysLeft.toInt()} ${t('days left', 'دن باقی')}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );

    final profitColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          Icons.trending_up,
          AppTheme.emerald,
          t('True Net Profit', 'اصل منافع'),
        ),
        const SizedBox(height: 6),
        Text(
          '${t('Today', 'آج')}: ${_money(profit.todayPaisa)}',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: profit.todayPaisa >= 0 ? AppTheme.emerald : AppTheme.crimson,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${t('This month', 'اس مہینے')}: ${_money(profit.monthPaisa)}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: profit.monthPaisa >= 0 ? AppTheme.emerald : AppTheme.crimson,
          ),
        ),
        muted(
          '${t('Expenses today', 'آج کے اخراجات')}: '
          '${_money(profit.expensesTodayPaisa)}',
        ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 760) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  runOutColumn,
                  const SizedBox(height: 16),
                  deadColumn,
                  if (!cashier) ...[const SizedBox(height: 16), profitColumn],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: runOutColumn),
                const SizedBox(width: 20),
                Expanded(child: deadColumn),
                if (!cashier) ...[
                  const SizedBox(width: 20),
                  Expanded(child: profitColumn),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _launch(BuildContext context, Uri uri) async {
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('Could not open the contact app.', 'رابطہ ایپ نہیں کھل سکی۔'),
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('Could not open the contact app.', 'رابطہ ایپ نہیں کھل سکی۔'),
            ),
          ),
        );
      }
    }
  }
}

List<_DaySales> _weekSeries(
  List<SalesInvoice> invoices,
  List<FinancialEntry> entries,
  DateTime today,
) {
  final result = <_DaySales>[];
  for (var offset = 6; offset >= 0; offset--) {
    final day = DateTime(today.year, today.month, today.day - offset);
    var cash = 0;
    var udhaar = 0;
    var wasooli = 0;
    for (final invoice in invoices) {
      if (!DateUtils.isSameDay(invoice.invoicedAt.toLocal(), day)) continue;
      final received = math.min(invoice.cashReceivedPaisa, invoice.totalPaisa);
      cash += received;
      if (invoice.totalPaisa > received) {
        udhaar += invoice.totalPaisa - received;
      }
    }
    for (final entry in entries) {
      if (entry.kind != 'customer_payment') continue;
      if (!DateUtils.isSameDay(entry.occurredAt.toLocal(), day)) continue;
      wasooli += entry.amountPaisa;
    }
    result.add(
      _DaySales(day: day, cash: cash, udhaar: udhaar, wasooli: wasooli),
    );
  }
  return result;
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.profile,
    required this.isUrdu,
    required this.name,
    required this.phone,
    required this.masked,
    required this.onToggleMask,
  });

  final LocalBusinessProfileData profile;
  final bool isUrdu;
  final String name;
  final String phone;
  final bool masked;
  final VoidCallback onToggleMask;

  @override
  Widget build(BuildContext context) {
    final color = businessBrandColor(profile);
    final details = businessProfileDetails(profile);
    final businessType = businessTypeFromPreferences(profile.preferencesJson);
    final city = details['city'] is String
        ? (details['city'] as String).trim()
        : '';
    final contact = [
      city,
      phone,
    ].where((value) => value.isNotEmpty).join(' · ');
    return Container(
      constraints: const BoxConstraints(minHeight: 168),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.14),
            color.withValues(alpha: 0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          AutoBusinessLogo(
            name: profile.name,
            color: color,
            isUrdu: isUrdu,
            imageData: profile.logoData,
            size: 68,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  contact.isEmpty
                      ? (isUrdu ? 'اس آلے میں محفوظ' : 'Saved on this device')
                      : contact,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(businessType.icon, size: 14, color: color),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          businessType.label(isUrdu),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: masked
                ? (isUrdu ? 'رقم دکھائیں' : 'Show amounts')
                : (isUrdu ? 'رقم چھپائیں' : 'Hide amounts'),
            onPressed: onToggleMask,
            icon: Icon(
              masked
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.day,
    required this.isUrdu,
    required this.expanded,
    required this.onExpansionChanged,
  });

  final DateTime day;
  final bool isUrdu;
  final bool expanded;
  final ValueChanged<bool> onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xffe6c77a);
    final ayah = dailyAyahFor(day);
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff102f28), Color(0xff174b3a)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_outlined, color: gold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  weekdayDateLabel(day, isUrdu: isUrdu),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            hijriDateLabel(day, isUrdu: isUrdu),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: gold,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Divider(color: Colors.white.withValues(alpha: 0.18), height: 1),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: expanded,
              onExpansionChanged: onExpansionChanged,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              iconColor: gold,
              collapsedIconColor: Colors.white70,
              title: Text(
                isUrdu ? 'روزانہ کی آیت' : 'Daily Ayah',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              children: [
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    ayah.arabic,
                    textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontFamily: 'NotoNaskhArabic',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (isUrdu) ...[
                  const SizedBox(height: 6),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      ayah.translation,
                      textAlign: TextAlign.right,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: Colors.white70),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onSecondary,
    this.secondaryTooltip,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onSecondary;
  final String? secondaryTooltip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 132),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: Colors.white, size: 24),
                  ),
                  const Spacer(),
                  if (onSecondary != null)
                    IconButton(
                      tooltip: secondaryTooltip,
                      visualDensity: VisualDensity.compact,
                      onPressed: onSecondary,
                      icon: Icon(Icons.arrow_forward, color: color, size: 20),
                    )
                  else
                    Icon(Icons.arrow_forward, color: color, size: 20),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.money,
    this.caption,
    this.footer,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String? caption;
  final int value;
  final String Function(int paisa) money;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                money(value),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: 2),
              Text(
                caption!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (footer != null) ...[
              const SizedBox(height: 6),
              Align(alignment: AlignmentDirectional.centerStart, child: footer),
            ],
          ],
        ),
      ),
    );
  }
}

class _SalesChart extends StatelessWidget {
  const _SalesChart({
    required this.days,
    required this.isUrdu,
    required this.maskMoney,
    required this.money,
    required this.shortMoney,
  });

  final List<_DaySales> days;
  final bool isUrdu;
  final bool maskMoney;
  final String Function(int paisa) money;
  final String Function(int paisa) shortMoney;

  static const _cashColor = AppTheme.emerald;
  static const _udhaarColor = AppTheme.amber;
  static const _wasooliColor = Color(0xff38BDF8);

  String _t(String en, String ur) => isUrdu ? ur : en;

  static const _weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _weekdaysUr = [
    'پیر',
    'منگل',
    'بدھ',
    'جمعرات',
    'جمعہ',
    'ہفتہ',
    'اتوار',
  ];

  @override
  Widget build(BuildContext context) {
    final maxValue = days.fold<int>(
      0,
      (max, day) =>
          math.max(max, math.max(day.cash, math.max(day.udhaar, day.wasooli))),
    );
    final safeMax = maxValue == 0 ? 1 : maxValue;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(
                'Cash, Credit & Payments Received · last 7 days',
                'نقد، ادھار اور وصولی · گزشتہ ۷ دن',
              ),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              _t(
                'Long-press a bar to see the exact amount.',
                'صحیح رقم دیکھنے کے لیے بار کو دبائے رکھیں۔',
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _Legend(color: _cashColor, label: _t('Cash sale', 'نقد فروخت')),
                _Legend(
                  color: _udhaarColor,
                  label: _t('Udhaar sale', 'ادھار فروخت'),
                ),
                _Legend(
                  color: _wasooliColor,
                  label: _t('Payment Received', 'وصولی'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 210,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final day in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          children: [
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _Bar(
                                    value: day.cash,
                                    maxValue: safeMax,
                                    color: _cashColor,
                                    tooltip:
                                        '${_t('Cash', 'نقد')} · ${money(day.cash)}',
                                  ),
                                  _Bar(
                                    value: day.udhaar,
                                    maxValue: safeMax,
                                    color: _udhaarColor,
                                    tooltip:
                                        '${_t('Udhaar', 'ادھار')} · ${money(day.udhaar)}',
                                  ),
                                  _Bar(
                                    value: day.wasooli,
                                    maxValue: safeMax,
                                    color: _wasooliColor,
                                    tooltip:
                                        '${_t('Payment Received', 'وصولی')} · ${money(day.wasooli)}',
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isUrdu
                                  ? _weekdaysUr[day.day.weekday - 1]
                                  : _weekdaysEn[day.day.weekday - 1],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${day.day.day}/${day.day.month}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            if (!maskMoney && maxValue > 0)
                              Text(
                                shortMoney(
                                  math.max(
                                    day.cash,
                                    math.max(day.udhaar, day.wasooli),
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                      fontSize: 9,
                                    ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (maxValue == 0) ...[
              const SizedBox(height: 8),
              Text(
                _t(
                  'No sales in the last 7 days yet.',
                  'گزشتہ ۷ دن میں ابھی کوئی فروخت نہیں۔',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.value,
    required this.maxValue,
    required this.color,
    required this.tooltip,
  });

  final int value;
  final int maxValue;
  final Color color;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final fraction = value <= 0 ? 0.0 : (value / maxValue).clamp(0.03, 1.0);
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: FractionallySizedBox(
          heightFactor: fraction,
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Green vs amber stacked ratio of today's cash and udhaar sales.
class _CashUdhaarRatio extends StatelessWidget {
  const _CashUdhaarRatio({
    required this.cashPaisa,
    required this.udhaarPaisa,
    required this.isUrdu,
    required this.masked,
    required this.money,
  });

  final int cashPaisa;
  final int udhaarPaisa;
  final bool isUrdu;
  final bool masked;
  final String Function(int paisa) money;

  String _t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    final total = cashPaisa + udhaarPaisa;
    final cashShare = total == 0 ? 0.0 : cashPaisa / total;
    final cashPercent = (cashShare * 100).round();
    final udhaarPercent = total == 0 ? 0 : 100 - cashPercent;
    final cashFlex = total == 0 ? 1 : (cashShare * 1000).round().clamp(1, 999);
    final udhaarFlex = 1000 - cashFlex;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.balance_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t('Cash vs Udhaar · today', 'نقد اور ادھار · آج'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 18,
                child: Row(
                  children: [
                    Expanded(
                      flex: cashFlex,
                      child: Container(color: AppTheme.emerald),
                    ),
                    Expanded(
                      flex: udhaarFlex,
                      child: Container(color: AppTheme.amber),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _RatioLabel(
                    color: AppTheme.emerald,
                    label: _t('Cash', 'نقد'),
                    percent: total == 0 ? '—' : '$cashPercent%',
                    value: masked ? '••••' : money(cashPaisa),
                  ),
                ),
                Expanded(
                  child: _RatioLabel(
                    color: AppTheme.amber,
                    label: _t('Udhaar', 'ادھار'),
                    percent: total == 0 ? '—' : '$udhaarPercent%',
                    value: masked ? '••••' : money(udhaarPaisa),
                  ),
                ),
              ],
            ),
            if (total == 0) ...[
              const SizedBox(height: 8),
              Text(
                _t('No sale yet today.', 'آج ابھی کوئی فروخت نہیں۔'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RatioLabel extends StatelessWidget {
  const _RatioLabel({
    required this.color,
    required this.label,
    required this.percent,
    required this.value,
  });

  final Color color;
  final String label;
  final String percent;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$label · $percent',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
      const SizedBox(height: 2),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    ],
  );
}

class _TopUdhaarPanel extends StatelessWidget {
  const _TopUdhaarPanel({
    required this.customers,
    required this.isUrdu,
    required this.businessName,
    required this.money,
    required this.onLaunch,
  });

  final List<_UdhaarCustomer> customers;
  final bool isUrdu;
  final String businessName;
  final String Function(int paisa) money;
  final Future<void> Function(BuildContext context, Uri uri) onLaunch;

  String _t(String en, String ur) => isUrdu ? ur : en;

  String _reminder(_UdhaarCustomer customer) {
    final amount = money(customer.balancePaisa);
    final shop = businessName.trim().isEmpty
        ? (isUrdu ? 'ہماری دکان' : 'our shop')
        : businessName;
    if (isUrdu) {
      return 'السلام علیکم ${customer.name} صاحب، $shop کے کھاتے میں آپ کے $amount باقی ہیں۔ براہِ کرم ادائیگی کی سہولت فرمائیں۔ شکریہ۔';
    }
    return 'Hello ${customer.name}, a balance of $amount is outstanding on your khata at $shop. Please arrange the payment at your convenience. Thank you.';
  }

  String _normalized(String raw) {
    var number = raw.replaceAll(RegExp(r'\D'), '');
    if (number.startsWith('00')) number = number.substring(2);
    if (number.startsWith('0')) number = '92${number.substring(1)}';
    if (number.length == 10 && number.startsWith('3')) number = '92$number';
    return number;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.people_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t('Top Udhaar Customers', 'سب سے زیادہ ادھار'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (customers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  _t('No open udhaar right now.', 'ابھی کوئی ادھار باقی نہیں۔'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              for (final customer in customers)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    customer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(money(customer.balancePaisa)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _t('Call', 'کال'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.call_outlined, size: 20),
                        onPressed: (customer.phone?.trim().isNotEmpty ?? false)
                            ? () => onLaunch(
                                context,
                                Uri(
                                  scheme: 'tel',
                                  path: customer.phone!.trim(),
                                ),
                              )
                            : null,
                      ),
                      IconButton(
                        tooltip: _t('WhatsApp reminder', 'واٹس ایپ یاددہانی'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.chat_outlined, size: 20),
                        onPressed: (customer.phone?.trim().isNotEmpty ?? false)
                            ? () {
                                final number = _normalized(customer.phone!);
                                if (number.isEmpty) return;
                                onLaunch(
                                  context,
                                  Uri.https('wa.me', '/$number', {
                                    'text': _reminder(customer),
                                  }),
                                );
                              }
                            : null,
                      ),
                      IconButton(
                        tooltip: _t('SMS reminder', 'ایس ایم ایس یاددہانی'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.sms_outlined, size: 20),
                        onPressed: (customer.phone?.trim().isNotEmpty ?? false)
                            ? () => onLaunch(
                                context,
                                Uri(
                                  scheme: 'sms',
                                  path: customer.phone!.trim(),
                                  queryParameters: {
                                    'body': _reminder(customer),
                                  },
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _RecentInvoicesPanel extends StatelessWidget {
  const _RecentInvoicesPanel({
    required this.invoices,
    required this.customersById,
    required this.isUrdu,
    required this.money,
    required this.onPrint,
  });

  final List<SalesInvoice> invoices;
  final Map<String, Customer> customersById;
  final bool isUrdu;
  final String Function(int paisa) money;
  final void Function(SalesInvoice invoice) onPrint;

  String _t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    final recent = invoices.take(5).toList();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t('Recent Invoices', 'حالیہ بل'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (recent.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  _t('No invoices yet.', 'ابھی کوئی بل نہیں۔'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              for (final invoice in recent)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    '${invoice.number} · ${customersById[invoice.customerId]?.shopName ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${money(invoice.totalPaisa)} · ${_date(invoice.invoicedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: _t('Stamped PDF', 'مہر والی پی ڈی ایف'),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    onPressed: () => onPrint(invoice),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
  }
}
