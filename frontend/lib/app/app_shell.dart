import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/database/database_providers.dart';
import '../core/database/local_database.dart';
import '../core/localization/app_strings.dart';
import '../features/customers/customers_page.dart';
import '../features/payments/financial_repository.dart';
import '../features/suppliers/suppliers_page.dart';
import '../features/purchases/purchases_page.dart';
import '../features/purchases/purchase_repository.dart';
import '../features/products/product_repository.dart';
import '../features/sales/sales_page.dart';
import '../features/sales/sales_repository.dart';
import '../features/payments/financial_page.dart';
import '../features/settings/business_profile_page.dart';
import '../shared/widgets/empty_state.dart';
import '../shared/widgets/business_identity_widgets.dart';
import 'app_destination.dart';

final _dashboardReceivablesProvider = StreamProvider<int>((ref) {
  final database = ref.watch(localDatabaseProvider);
  return database.select(database.customerLedgerEntries).watch().map((entries) {
    final balances = <String, int>{};
    for (final entry in entries) {
      balances.update(
        entry.customerId,
        (balance) => balance + entry.receivableDeltaPaisa,
        ifAbsent: () => entry.receivableDeltaPaisa,
      );
    }
    return balances.values.fold<int>(
      0,
      (total, balance) => total + (balance > 0 ? balance : 0),
    );
  });
});

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    required this.locale,
    required this.onToggleLanguage,
    required this.businessProfile,
    super.key,
  });

  final Locale locale;
  final VoidCallback onToggleLanguage;
  final LocalBusinessProfileData businessProfile;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _selectedIndex = 0;

  bool get _isUrdu => widget.locale.languageCode == 'ur';

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final destinations = AppDestination.all;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 760;
        final extendRail = constraints.maxWidth >= 1120;

        return Scaffold(
          appBar: AppBar(
            title: _selectedIndex == 0
                ? VipBusinessHeader(
                    profile: widget.businessProfile,
                    isUrdu: _isUrdu,
                    compact: true,
                  )
                : Text(strings.destinationTitle(destinations[_selectedIndex])),
            actions: [
              TextButton(
                onPressed: widget.onToggleLanguage,
                child: Text(_isUrdu ? 'English' : 'اردو'),
              ),
              const SizedBox(width: 12),
            ],
          ),
          drawer: useRail
              ? null
              : _MobileDrawer(
                  selectedIndex: _selectedIndex,
                  onSelect: _selectDestination,
                  profile: widget.businessProfile,
                ),
          body: Row(
            children: [
              if (useRail) ...[
                NavigationRail(
                  extended: extendRail,
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _selectDestination,
                  labelType: extendRail
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.selected,
                  destinations: [
                    for (final destination in destinations)
                      NavigationRailDestination(
                        icon: Icon(destination.icon),
                        selectedIcon: Icon(destination.selectedIcon),
                        label: Text(strings.destinationTitle(destination)),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.025),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_selectedIndex),
                    child: _selectedIndex == 0
                        ? _DashboardPage(
                            isUrdu: _isUrdu,
                            profile: widget.businessProfile,
                            onSelectDestination: _selectDestination,
                          )
                        : switch (destinations[_selectedIndex]) {
                            AppDestination.stock => StockAndProductsPage(
                              isUrdu: _isUrdu,
                            ),
                            AppDestination.purchases => PurchasesPage(
                              isUrdu: _isUrdu,
                            ),
                            AppDestination.sales => SalesPage(isUrdu: _isUrdu),
                            AppDestination.customers => CustomersPage(
                              isUrdu: _isUrdu,
                            ),
                            AppDestination.suppliers => SuppliersPage(
                              isUrdu: _isUrdu,
                            ),
                            AppDestination.payments => FinancialPage(
                              isUrdu: _isUrdu,
                              initialTab: 0,
                            ),
                            AppDestination.khata => FinancialPage(
                              isUrdu: _isUrdu,
                              initialTab: 1,
                            ),
                            AppDestination.settings => BusinessProfilePage(
                              isUrdu: _isUrdu,
                            ),
                            _ => _ModulePlaceholder(
                              destination: destinations[_selectedIndex],
                              isUrdu: _isUrdu,
                            ),
                          },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MobileDrawer extends StatelessWidget {
  const _MobileDrawer({
    required this.selectedIndex,
    required this.onSelect,
    required this.profile,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final LocalBusinessProfileData profile;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final destinations = AppDestination.all;

    return NavigationDrawer(
      selectedIndex: selectedIndex,
      onDestinationSelected: (index) {
        onSelect(index);
        Navigator.of(context).pop();
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 20, 16),
          child: VipBusinessHeader(profile: profile, compact: true),
        ),
        for (final destination in destinations)
          NavigationDrawerDestination(
            icon: Icon(destination.icon),
            selectedIcon: Icon(destination.selectedIcon),
            label: Text(strings.destinationTitle(destination)),
          ),
      ],
    );
  }
}

class _DashboardPage extends ConsumerStatefulWidget {
  const _DashboardPage({
    required this.isUrdu,
    required this.profile,
    required this.onSelectDestination,
  });

  final bool isUrdu;
  final LocalBusinessProfileData profile;
  final ValueChanged<int> onSelectDestination;

  @override
  ConsumerState<_DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<_DashboardPage>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  late final AnimationController _entranceController;

  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    )..forward();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(salesInvoicesProvider);
    final receivables = ref.watch(_dashboardReceivablesProvider);
    final inventory = ref.watch(inventorySummaryProvider);
    final accounts = ref.watch(financialAccountsProvider);
    final financialEntries = ref.watch(financialEntriesProvider);
    final query = _searchController.text.trim().toLowerCase();
    final color = businessBrandColor(widget.profile);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.16)),
                ),
                child: VipBusinessHeader(
                  profile: widget.profile,
                  isUrdu: isUrdu,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                t('Your business at a glance', 'آپ کے کاروبار کا خلاصہ'),
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 820
                      ? 4
                      : constraints.maxWidth >= 520
                      ? 2
                      : 1;
                  final cardWidth =
                      (constraints.maxWidth - (columns - 1) * 12) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: cardWidth,
                        child: _stagger(
                          0,
                          _KpiCard(
                            icon: Icons.point_of_sale_outlined,
                            color: const Color(0xff16845b),
                            label: t("Today's sales", 'آج کی فروخت'),
                            value: invoices.when(
                              data: (rows) {
                                final now = DateTime.now();
                                final start = DateTime(
                                  now.year,
                                  now.month,
                                  now.day,
                                );
                                final end = start.add(const Duration(days: 1));
                                final total = rows
                                    .where((invoice) {
                                      final date = invoice.invoicedAt.toLocal();
                                      return !date.isBefore(start) &&
                                          date.isBefore(end);
                                    })
                                    .fold<int>(
                                      0,
                                      (sum, invoice) =>
                                          sum + invoice.totalPaisa,
                                    );
                                return _moneyWithCurrency(
                                  total,
                                  widget.profile.currencyCode,
                                );
                              },
                              loading: () => '…',
                              error: (error, _) => '!',
                            ),
                            errorDetails: invoices.hasError
                                ? invoices.error.toString()
                                : null,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: _stagger(
                          1,
                          _KpiCard(
                            icon: Icons.account_balance_wallet_outlined,
                            color: const Color(0xffd18a1c),
                            label: t('Total receivables', 'کل ادھار'),
                            value: receivables.when(
                              data: (amount) => _moneyWithCurrency(
                                amount,
                                widget.profile.currencyCode,
                              ),
                              loading: () => '…',
                              error: (_, _) => '!',
                            ),
                            errorDetails: receivables.hasError
                                ? receivables.error.toString()
                                : null,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: _stagger(
                          2,
                          _KpiCard(
                            icon: Icons.inventory_2_outlined,
                            color: const Color(0xffc64b48),
                            label: t('Low stock alerts', 'کم اسٹاک کی تنبیہ'),
                            value: inventory.when(
                              data: (rows) => rows
                                  .where(
                                    (row) =>
                                        row.product.isActive &&
                                        row.quantityMicros <=
                                            row.product.minimumStockMicros,
                                  )
                                  .length
                                  .toString(),
                              loading: () => '…',
                              error: (_, _) => '!',
                            ),
                            errorDetails: inventory.hasError
                                ? inventory.error.toString()
                                : null,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: _stagger(
                          3,
                          _CashBankKpi(
                            key: ValueKey(financialEntries.value?.length),
                            accounts: accounts,
                            repository: ref.watch(financialRepositoryProvider),
                            currency: widget.profile.currencyCode,
                            label: t('Cash / bank balance', 'نقد / بینک بیلنس'),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              Text(
                t('Quick actions', 'فوری کارروائیاں'),
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _QuickAction(
                    icon: Icons.add_shopping_cart,
                    label: t('New sale', 'نئی فروخت'),
                    onTap: () =>
                        widget.onSelectDestination(AppDestination.sales.index),
                  ),
                  _QuickAction(
                    icon: Icons.payments_outlined,
                    label: t('Receive payment', 'وصولی'),
                    onTap: () => widget.onSelectDestination(
                      AppDestination.payments.index,
                    ),
                  ),
                  _QuickAction(
                    icon: Icons.add_box_outlined,
                    label: t('Add product', 'نیا آئٹم'),
                    onTap: () =>
                        widget.onSelectDestination(AppDestination.stock.index),
                  ),
                  _QuickAction(
                    icon: Icons.person_add_alt_1_outlined,
                    label: t('Add customer', 'نیا گاہک'),
                    onTap: () => widget.onSelectDestination(
                      AppDestination.customers.index,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t('Products & stock', 'اشیا اور دستیاب اسٹاک'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        widget.onSelectDestination(AppDestination.stock.index),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: Text(t('Manage', 'انتظام')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t('Search products', 'اشیا تلاش کریں'),
                ),
              ),
              const SizedBox(height: 12),
              inventory.when(
                data: (rows) {
                  final products = rows
                      .where(
                        (row) =>
                            row.product.isActive &&
                            (query.isEmpty ||
                                row.product.name.toLowerCase().contains(
                                  query,
                                ) ||
                                row.product.sku.toLowerCase().contains(query)),
                      )
                      .toList();
                  if (products.isEmpty) {
                    return EmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: query.isEmpty
                          ? t('No products yet', 'ابھی کوئی آئٹم موجود نہیں')
                          : t('No matching products', 'کوئی آئٹم نہیں ملا'),
                      message: t(
                        'Add products to see current stock and prices here.',
                        'موجودہ اسٹاک اور قیمتیں دیکھنے کے لیے آئٹم شامل کریں۔',
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final row in products)
                        _StockProductTile(
                          key: ValueKey(row.product.id),
                          row: row,
                          isUrdu: isUrdu,
                          currency: widget.profile.currencyCode,
                          onTap: () => widget.onSelectDestination(
                            AppDestination.stock.index,
                          ),
                        ),
                    ],
                  );
                },
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => EmptyState(
                  icon: Icons.error_outline,
                  title: t(
                    'Products could not be loaded',
                    'آئٹمز لوڈ نہیں ہو سکے',
                  ),
                  message: '$error',
                ),
              ),
              const SizedBox(height: 20),
              _BusinessDefaultsCard(
                isUrdu: isUrdu,
                strings: AppStrings.of(context),
                currency: widget.profile.currencyCode,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stagger(int index, Widget child) {
    final start = index * 0.12;
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: _entranceController,
        curve: Interval(start, 1, curve: Curves.easeOut),
      ),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _entranceController,
                curve: Interval(start, 1, curve: Curves.easeOutCubic),
              ),
            ),
        child: child,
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
    this.errorDetails,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? errorDetails;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 14),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Tooltip(
            message: errorDetails ?? '',
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CashBankKpi extends StatelessWidget {
  const _CashBankKpi({
    super.key,
    required this.accounts,
    required this.repository,
    required this.currency,
    required this.label,
  });

  final AsyncValue<List<FinancialAccount>> accounts;
  final FinancialRepository repository;
  final String currency;
  final String label;

  @override
  Widget build(BuildContext context) => accounts.when(
    data: (rows) {
      final selected = rows
          .where((account) => account.kind == 'cash' || account.kind == 'bank')
          .toList();
      return FutureBuilder<int>(
        future:
            Future.wait(
              selected.map((account) => repository.accountBalance(account.id)),
            ).then(
              (amounts) => amounts.fold<int>(0, (sum, amount) => sum + amount),
            ),
        builder: (context, snapshot) => _KpiCard(
          icon: Icons.account_balance_outlined,
          color: const Color(0xff3976ba),
          label: label,
          value: snapshot.hasError
              ? '!'
              : snapshot.hasData
              ? _moneyWithCurrency(snapshot.data!, currency)
              : '…',
          errorDetails: snapshot.error?.toString(),
        ),
      );
    },
    loading: () => _KpiCard(
      icon: Icons.account_balance_outlined,
      color: const Color(0xff3976ba),
      label: label,
      value: '…',
    ),
    error: (error, _) => _KpiCard(
      icon: Icons.account_balance_outlined,
      color: const Color(0xff3976ba),
      label: label,
      value: '!',
      errorDetails: error.toString(),
    ),
  );
}

class _QuickAction extends StatefulWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_QuickAction> createState() => _QuickActionState();
}

class _QuickActionState extends State<_QuickAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed ? 0.97 : 1,
    duration: const Duration(milliseconds: 120),
    child: Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon),
              const SizedBox(width: 8),
              Text(widget.label),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StockProductTile extends StatefulWidget {
  const _StockProductTile({
    required super.key,
    required this.row,
    required this.isUrdu,
    required this.currency,
    required this.onTap,
  });

  final InventoryBalance row;
  final bool isUrdu;
  final String currency;
  final VoidCallback onTap;

  @override
  State<_StockProductTile> createState() => _StockProductTileState();
}

class _StockProductTileState extends State<_StockProductTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.row.product;
    final lowStock = widget.row.quantityMicros <= product.minimumStockMicros;
    final color = lowStock ? const Color(0xffb54745) : const Color(0xff27815f);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 320),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - value)),
          child: child,
        ),
      ),
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1,
        duration: const Duration(milliseconds: 120),
        child: Card(
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.1),
                    foregroundColor: color,
                    child: const Icon(Icons.inventory_2_outlined),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.isUrdu ? 'فی یونٹ قیمت' : 'Unit price'} · ${widget.currency} ${_moneyWithCurrency(product.sellingPricePaisa, '')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${formatScaled(widget.row.quantityMicros, scaleDigits: 6)} ${product.baseUnit}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _moneyWithCurrency(int paisa, String currency) {
  final amount = formatScaled(paisa, scaleDigits: 2);
  return currency.isEmpty ? amount : '$currency $amount';
}

class _BusinessDefaultsCard extends StatelessWidget {
  const _BusinessDefaultsCard({
    required this.isUrdu,
    required this.strings,
    required this.currency,
  });

  final bool isUrdu;
  final AppStrings strings;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 32,
          runSpacing: 16,
          children: [
            _DefaultValue(
              label: isUrdu ? 'کرنسی' : 'Currency',
              value: currency,
            ),
            _DefaultValue(
              label: isUrdu ? 'ٹائم زون' : 'Time zone',
              value: AppConfig.timeZone,
            ),
            _DefaultValue(
              label: isUrdu ? 'زبانیں' : 'Languages',
              value: strings.languageNames,
            ),
          ],
        ),
      ),
    );
  }
}

class _DefaultValue extends StatelessWidget {
  const _DefaultValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 5),
          Text(value, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _ModulePlaceholder extends StatelessWidget {
  const _ModulePlaceholder({required this.destination, required this.isUrdu});

  final AppDestination destination;
  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final title = strings.destinationTitle(destination);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: EmptyState(
            icon: destination.icon,
            title: isUrdu
                ? 'یہ حصہ ابھی تیار نہیں'
                : '$title is not available yet',
            message: isUrdu
                ? 'اس مرحلے میں صرف ایپ کی بنیاد اور نیویگیشن شامل ہیں۔ کاروباری خصوصیات منظور شدہ مراحل میں بنائی جائیں گی۔'
                : 'This foundation phase includes the app shell and navigation only. Business features will be built in their approved phases.',
          ),
        ),
      ),
    );
  }
}
