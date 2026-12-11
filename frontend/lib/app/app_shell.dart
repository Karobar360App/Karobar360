import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/business/custom_business_config.dart';
import '../core/database/database_providers.dart';
import '../core/database/local_database.dart';
import '../core/localization/app_strings.dart';
import '../core/security/app_lock_service.dart';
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
import '../features/settings/business_profile_repository.dart';
import '../shared/widgets/empty_state.dart';
import '../shared/widgets/business_identity_widgets.dart';
import '../shared/widgets/daily_barkat_ayah_card.dart';
import '../shared/widgets/smart_product_icon.dart';
import '../shared/widgets/udhaar_contact_actions.dart';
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

final _dashboardUdhaarAlertsProvider = StreamProvider<List<_UdhaarAlert>>((
  ref,
) {
  final database = ref.watch(localDatabaseProvider);
  const query = '''
    SELECT 'customer' AS kind, c.id AS contact_id, c.shop_name AS name,
           c.phone AS phone, balances.balance AS balance, dues.due_date AS due_date
    FROM customers c
    JOIN (
      SELECT customer_id, SUM(receivable_delta_paisa) AS balance
      FROM customer_ledger_entries GROUP BY customer_id
    ) balances ON balances.customer_id = c.id
    LEFT JOIN (
      SELECT customer_id, MIN(due_date) AS due_date
      FROM sales_invoices WHERE due_date IS NOT NULL GROUP BY customer_id
    ) dues ON dues.customer_id = c.id
    WHERE balances.balance > 0
    UNION ALL
    SELECT 'supplier' AS kind, s.id AS contact_id, s.name AS name,
           s.phone AS phone, balances.balance AS balance, dues.due_date AS due_date
    FROM suppliers s
    JOIN (
      SELECT supplier_id, SUM(payable_delta_paisa) AS balance
      FROM supplier_ledger_entries GROUP BY supplier_id
    ) balances ON balances.supplier_id = s.id
    LEFT JOIN (
      SELECT supplier_id, MIN(due_date) AS due_date
      FROM purchase_receipts WHERE due_date IS NOT NULL GROUP BY supplier_id
    ) dues ON dues.supplier_id = s.id
    WHERE balances.balance > 0
    ORDER BY due_date
  ''';

  return database
      .customSelect(
        query,
        readsFrom: {
          database.customers,
          database.customerLedgerEntries,
          database.salesInvoices,
          database.suppliers,
          database.supplierLedgerEntries,
          database.purchaseReceipts,
        },
      )
      .watch()
      .map(
        (rows) => rows
            .map(
              (row) => _UdhaarAlert(
                kind: row.read<String>('kind'),
                id: row.read<String>('contact_id'),
                name: row.read<String>('name'),
                phone: row.readNullable<String>('phone'),
                balancePaisa: row.read<int>('balance'),
                dueDate: row.readNullable<int>('due_date') == null
                    ? null
                    : DateTime.fromMillisecondsSinceEpoch(
                        row.read<int>('due_date'),
                        isUtc: true,
                      ).toLocal(),
              ),
            )
            .toList(),
      );
});

class _UdhaarAlert {
  const _UdhaarAlert({
    required this.kind,
    required this.id,
    required this.name,
    required this.phone,
    required this.balancePaisa,
    required this.dueDate,
  });

  final String kind;
  final String id;
  final String name;
  final String? phone;
  final int balancePaisa;
  final DateTime? dueDate;

  bool get isPayable => kind == 'supplier';
  DateTime? get dueDay =>
      dueDate == null ? null : DateUtils.dateOnly(dueDate!.toLocal());
  int? get daysUntilDue {
    final day = dueDay;
    if (day == null) return null;
    return day.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  }
}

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

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _locked = false;
  bool _startQuickSale = false;
  bool _stockLowOnly = false;

  bool get _isUrdu => widget.locale.languageCode == 'ur';

  void _selectDestination(int index) {
    setState(() {
      _selectedIndex = index;
      _stockLowOnly = false;
    });
  }

  void _openLowStockList() {
    setState(() {
      _selectedIndex = AppDestination.stock.index;
      _stockLowOnly = true;
    });
  }

  void _launchQuickSale() {
    setState(() {
      _selectedIndex = AppDestination.sales.index;
      _startQuickSale = true;
    });
  }

  void _quickSaleLaunchHandled() {
    if (_startQuickSale) setState(() => _startQuickSale = false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = AppLockService.isEnabled(widget.businessProfile);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Do not auto-lock on brief inactive/paused (e.g. tab switch). Only lock
    // when explicitly requested via the Lock icon.
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final destinations = AppDestination.all;
    final primaryDestinations = AppDestination.primary;
    final businessProfile =
        ref.watch(activeBusinessProfileProvider).value ??
        widget.businessProfile;
    final lowStockCount =
        ref
            .watch(inventorySummaryProvider)
            .asData
            ?.value
            .where(
              (row) =>
                  row.product.isActive &&
                  !row.product.isService &&
                  row.quantityMicros <= row.product.minimumStockMicros,
            )
            .length ??
        0;

    if (_locked && AppLockService.isEnabled(businessProfile)) {
      return Scaffold(
        appBar: AppBar(
          actions: [
            TextButton(
              onPressed: widget.onToggleLanguage,
              child: Text(_isUrdu ? 'انگریزی' : 'اردو'),
            ),
          ],
        ),
        body: _LockedWorkspace(
          profile: businessProfile,
          isUrdu: _isUrdu,
          onUnlocked: () => setState(() => _locked = false),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 760;
        final extendRail = constraints.maxWidth >= 1120;
        final primarySelectionIndex = _primarySelectionIndex(
          primaryDestinations,
          _selectedIndex,
        );

        return Scaffold(
          appBar: AppBar(
            title: _selectedIndex == 0
                ? VipBusinessHeader(
                    profile: businessProfile,
                    isUrdu: _isUrdu,
                    compact: true,
                  )
                : Text(
                    strings.destinationTitle(destinations[_selectedIndex]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            titleSpacing: 16,
            actions: [
              if (AppLockService.isEnabled(businessProfile))
                IconButton(
                  tooltip: _isUrdu ? 'لاک کریں' : 'Lock now',
                  onPressed: () => setState(() => _locked = true),
                  icon: const Icon(Icons.lock_outline),
                ),
              PopupMenuButton<AppDestination>(
                tooltip: _isUrdu ? 'مزید' : 'More',
                icon: const Icon(Icons.more_horiz),
                onSelected: (destination) =>
                    _selectDestination(destination.index),
                itemBuilder: (context) => [
                  PopupMenuItem<AppDestination>(
                    enabled: false,
                    child: Text(_isUrdu ? 'مزید صفحات' : 'More pages'),
                  ),
                  for (final destination in AppDestination.secondary)
                    PopupMenuItem(
                      value: destination,
                      child: Text(strings.destinationTitle(destination)),
                    ),
                ],
              ),
              TextButton(
                onPressed: widget.onToggleLanguage,
                child: Text(_isUrdu ? 'انگریزی' : 'اردو'),
              ),
              const SizedBox(width: 12),
            ],
          ),
          drawer: useRail
              ? null
              : _MobileDrawer(
                  selectedIndex: _selectedIndex,
                  onSelect: _selectDestination,
                  profile: businessProfile,
                  lowStockCount: lowStockCount,
                ),
          body: Row(
            children: [
              if (useRail) ...[
                NavigationRail(
                  extended: extendRail,
                  selectedIndex: primarySelectionIndex,
                  onDestinationSelected: (index) =>
                      _selectDestination(primaryDestinations[index].index),
                  labelType: extendRail
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.selected,
                  destinations: [
                    for (final destination in primaryDestinations)
                      NavigationRailDestination(
                        icon: _destinationIcon(
                          destination,
                          selected: false,
                          lowStockCount: lowStockCount,
                        ),
                        selectedIcon: _destinationIcon(
                          destination,
                          selected: true,
                          lowStockCount: lowStockCount,
                        ),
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
                            profile: businessProfile,
                            onSelectDestination: _selectDestination,
                            onOpenLowStock: _openLowStockList,
                            onQuickSale: _launchQuickSale,
                          )
                        : switch (destinations[_selectedIndex]) {
                            AppDestination.stock => StockAndProductsPage(
                              isUrdu: _isUrdu,
                              lowStockOnly: _stockLowOnly,
                            ),
                            AppDestination.purchases => PurchasesPage(
                              isUrdu: _isUrdu,
                            ),
                            AppDestination.sales => SalesPage(
                              isUrdu: _isUrdu,
                              startQuickSale: _startQuickSale,
                              onQuickSaleLaunchHandled: _quickSaleLaunchHandled,
                            ),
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
          bottomNavigationBar: useRail
              ? null
              : NavigationBar(
                  selectedIndex: primarySelectionIndex,
                  onDestinationSelected: (index) =>
                      _selectDestination(primaryDestinations[index].index),
                  destinations: [
                    for (final destination in primaryDestinations)
                      NavigationDestination(
                        icon: _destinationIcon(
                          destination,
                          selected: false,
                          lowStockCount: lowStockCount,
                        ),
                        selectedIcon: _destinationIcon(
                          destination,
                          selected: true,
                          lowStockCount: lowStockCount,
                        ),
                        label: _primaryNavigationLabel(destination, _isUrdu),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

int _primarySelectionIndex(
  List<AppDestination> destinations,
  int selectedIndex,
) {
  final index = destinations.indexWhere(
    (destination) => destination.index == selectedIndex,
  );
  return index < 0 ? 0 : index;
}

Widget _destinationIcon(
  AppDestination destination, {
  required bool selected,
  required int lowStockCount,
}) {
  final icon = Icon(selected ? destination.selectedIcon : destination.icon);
  if (destination != AppDestination.stock || lowStockCount <= 0) {
    return icon;
  }
  return Badge(
    label: Text(lowStockCount > 99 ? '99+' : '$lowStockCount'),
    backgroundColor: const Color(0xffc62828),
    textColor: Colors.white,
    child: icon,
  );
}

class _LockedWorkspace extends ConsumerStatefulWidget {
  const _LockedWorkspace({
    required this.profile,
    required this.isUrdu,
    required this.onUnlocked,
  });

  final LocalBusinessProfileData profile;
  final bool isUrdu;
  final VoidCallback onUnlocked;

  @override
  ConsumerState<_LockedWorkspace> createState() => _LockedWorkspaceState();
}

class _LockedWorkspaceState extends ConsumerState<_LockedWorkspace> {
  final _pin = TextEditingController();
  String? _error;
  bool _checking = false;
  bool _biometricChecking = false;
  bool? _biometricSupported;

  @override
  void initState() {
    super.initState();
    AppLockService.canCheckBiometrics().then((supported) {
      if (mounted) setState(() => _biometricSupported = supported);
    });
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _unlockWithBiometric() async {
    setState(() {
      _biometricChecking = true;
      _error = null;
    });
    try {
      final ok = await AppLockService.authenticateBiometric(
        context: context,
        isUrdu: widget.isUrdu,
      );
      if (!mounted) return;
      if (ok) {
        widget.onUnlocked();
      } else {
        setState(
          () => _error = widget.isUrdu
              ? 'بیومیٹرک تصدیق نہیں ہوئی۔ پِن استعمال کریں۔'
              : 'Biometric verification failed. Use your PIN.',
        );
      }
    } finally {
      if (mounted) setState(() => _biometricChecking = false);
    }
  }

  Future<void> _unlockWithPin() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final valid = await AppLockService.verify(
        ref.read(businessProfileRepositoryProvider),
        widget.profile,
        _pin.text,
      );
      if (!mounted) return;
      if (valid) {
        widget.onUnlocked();
      } else {
        setState(
          () => _error = widget.isUrdu
              ? 'حفاظتی پن درست نہیں۔'
              : 'Incorrect security PIN.',
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(widget.profile.brandColorArgb ?? 0xff047857);
    final biometricAvailable =
        AppLockService.biometricEnabled(widget.profile) &&
        _biometricSupported == true;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AutoBusinessLogo(
                name: widget.profile.name,
                color: color,
                isUrdu: widget.isUrdu,
                imageData: widget.profile.logoData,
                size: 72,
              ),
              const SizedBox(height: 12),
              Text(
                widget.profile.name,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                widget.isUrdu ? 'کام سے پہلے تصدیق کریں' : 'Unlock to continue',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.black54),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (biometricAvailable)
                _BiometricCard(
                  checking: _biometricChecking,
                  isUrdu: widget.isUrdu,
                  onAuthenticate: _unlockWithBiometric,
                ),
              if (biometricAvailable) const SizedBox(height: 16),
              const SizedBox(height: 16),
              TextField(
                controller: _pin,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 4,
                onSubmitted: (_) => _unlockWithPin(),
                decoration: InputDecoration(
                  errorText: _error,
                  labelText: widget.isUrdu
                      ? 'مالک کا پاس ورڈ (چار ہندسے)'
                      : 'Owner Password (4 digits)',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: (_checking || _biometricChecking)
                          ? null
                          : _unlockWithPin,
                      child: _checking
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(widget.isUrdu ? 'کھولیں' : 'Unlock'),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BiometricCard extends StatelessWidget {
  const _BiometricCard({
    required this.checking,
    required this.isUrdu,
    required this.onAuthenticate,
  });

  final bool checking;
  final bool isUrdu;
  final VoidCallback onAuthenticate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: checking ? null : onAuthenticate,
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xff047857),
          side: const BorderSide(color: Color(0xff047857)),
          minimumSize: const Size.fromHeight(52),
        ),
        icon: checking
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.fingerprint),
        label: Text(
          isUrdu
              ? 'فنگر پرنٹ، فیس یا پیٹرن سے کھولیں · Unlock with Fingerprint / Face / Pattern'
              : 'Unlock with Fingerprint / Face / Pattern · فنگر پرنٹ، فیس یا پیٹرن سے کھولیں',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _MobileDrawer extends StatelessWidget {
  const _MobileDrawer({
    required this.selectedIndex,
    required this.onSelect,
    required this.profile,
    this.lowStockCount = 0,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final LocalBusinessProfileData profile;
  final int lowStockCount;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: VipBusinessHeader(profile: profile, compact: true),
            ),
            for (final destination in AppDestination.primary)
              _drawerDestination(
                context,
                destination,
                selectedIndex,
                onSelect,
                strings,
              ),
            const Divider(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                strings.isUrdu ? 'مزید صفحات' : 'More pages',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final destination in AppDestination.secondary)
              _drawerDestination(
                context,
                destination,
                selectedIndex,
                onSelect,
                strings,
              ),
          ],
        ),
      ),
    );
  }

  Widget _drawerDestination(
    BuildContext context,
    AppDestination destination,
    int selectedIndex,
    ValueChanged<int> onSelect,
    AppStrings strings,
  ) => ListTile(
    minTileHeight: 48,
    selected: destination.index == selectedIndex,
    leading: _destinationIcon(
      destination,
      selected: destination.index == selectedIndex,
      lowStockCount: lowStockCount,
    ),
    title: Text(strings.destinationTitle(destination)),
    onTap: () {
      onSelect(destination.index);
      Navigator.of(context).pop();
    },
  );
}

String _primaryNavigationLabel(AppDestination destination, bool isUrdu) =>
    switch (destination) {
      AppDestination.dashboard => isUrdu ? 'ہوم' : 'Home',
      AppDestination.sales => isUrdu ? 'فروخت' : 'Sales',
      AppDestination.customers => isUrdu ? 'گاہک' : 'Customers',
      AppDestination.stock => isUrdu ? 'سامان' : 'Stock',
      AppDestination.settings => isUrdu ? 'ترتیبات' : 'Settings',
      _ => '',
    };

class _DashboardPage extends ConsumerStatefulWidget {
  const _DashboardPage({
    required this.isUrdu,
    required this.profile,
    required this.onSelectDestination,
    required this.onOpenLowStock,
    required this.onQuickSale,
  });

  final bool isUrdu;
  final LocalBusinessProfileData profile;
  final ValueChanged<int> onSelectDestination;
  final VoidCallback onOpenLowStock;
  final VoidCallback onQuickSale;

  @override
  ConsumerState<_DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<_DashboardPage>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  late final AnimationController _entranceController;
  bool? _showIslamicContentOverride;

  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  Future<void> _showIslamicContent() async {
    final previous = _showIslamicContentOverride;
    setState(() => _showIslamicContentOverride = true);
    try {
      final config = CustomBusinessConfig.fromPreferences(
        widget.profile.preferencesJson,
      ).copyWith(showIslamicContent: true);
      await ref
          .read(businessProfileRepositoryProvider)
          .saveCustomBusinessConfig(widget.profile.id, config);
    } catch (error) {
      if (!mounted) return;
      setState(() => _showIslamicContentOverride = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
      );
  }
  }

  Future<void> _hideIslamicContent() async {
    final previous = _showIslamicContentOverride;
    setState(() => _showIslamicContentOverride = false);
    try {
      final config = CustomBusinessConfig.fromPreferences(
        widget.profile.preferencesJson,
      ).copyWith(showIslamicContent: false);
      await ref
          .read(businessProfileRepositoryProvider)
          .saveCustomBusinessConfig(widget.profile.id, config);
    } catch (error) {
      if (!mounted) return;
      setState(() => _showIslamicContentOverride = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
      );
    }
  }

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
    final udhaarAlerts = ref.watch(_dashboardUdhaarAlertsProvider);
    final inventory = ref.watch(inventorySummaryProvider);
    final accounts = ref.watch(financialAccountsProvider);
    final financialEntries = ref.watch(financialEntriesProvider);
    final query = _searchController.text.trim().toLowerCase();
    final color = businessBrandColor(widget.profile);
    final config = CustomBusinessConfig.fromPreferences(
      widget.profile.preferencesJson,
    );
    final showIslamicContent =
        _showIslamicContentOverride ?? config.showIslamicContent;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
               DailyBarkatAyahCard(
                 isUrdu: isUrdu,
                 showIslamicContent: showIslamicContent,
                 onHide: _hideIslamicContent,
                 onShow: _showIslamicContent,
               ),
              const SizedBox(height: 18),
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
              _buildUdhaarSection(context, udhaarAlerts),
              _buildLowStockBanner(context, inventory),
              const SizedBox(height: 28),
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
                                  isUrdu,
                                );
                              },
                              loading: () => '…',
                              error: (error, _) => '!',
                            ),
                            errorDetails: invoices.hasError
                                ? isUrdu
                                      ? 'فروخت کی رقم لوڈ نہیں ہو سکی۔'
                                      : "Could not load today's sales total."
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
                            label: t(
                              'Credit & Dues Overview',
                              'ادھار اور واجبات کا خلاصہ',
                            ),
                            value: receivables.when(
                              data: (amount) => _moneyWithCurrency(
                                amount,
                                widget.profile.currencyCode,
                                isUrdu,
                              ),
                              loading: () => '…',
                              error: (_, _) => '!',
                            ),
                            errorDetails: receivables.hasError
                                ? isUrdu
                                      ? 'بقایا رقم لوڈ نہیں ہو سکی۔'
                                      : 'Could not load credit and dues.'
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
                                        !row.product.isService &&
                                        row.quantityMicros <=
                                            row.product.minimumStockMicros,
                                  )
                                  .length
                                  .toString(),
                              loading: () => '…',
                              error: (_, _) => '!',
                            ),
                            errorDetails: inventory.hasError
                                ? isUrdu
                                      ? 'ذخیرے کی تفصیل لوڈ نہیں ہو سکی۔'
                                      : 'Could not load stock details.'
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
                            isUrdu: isUrdu,
                            label: t(
                              'Cash / bank balance',
                              'کیش / بینک میں رقم',
                            ),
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
                    icon: Icons.point_of_sale,
                    label: t('Quick Cash Sale', 'نقد کاؤنٹر بل'),
                    onTap: widget.onQuickSale,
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
                      t('Products & stock', 'سامان اور دستیاب ذخیرہ'),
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
              const SizedBox(height: 16),
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t('Search products', 'سامان تلاش کریں'),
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
                  message: AppStrings.of(context).errorMessage(error),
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

  Widget _buildLowStockBanner(
    BuildContext context,
    AsyncValue<List<InventoryBalance>> inventory,
  ) {
    final rows = inventory.asData?.value ?? const <InventoryBalance>[];
    final lowCount = rows
        .where(
          (row) =>
              row.product.isActive &&
              !row.product.isService &&
              row.quantityMicros <= row.product.minimumStockMicros,
        )
        .length;
    if (lowCount <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: const Color(0xffc62828),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: widget.onOpenLowStock,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.white),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    isUrdu
                        ? '$lowCount اشیاء ختم ہونے والی ہیں — دوبارہ آرڈر کے لیے ٹیپ کریں'
                        : '⚠️ $lowCount Items Running Low — Tap to Reorder / $lowCount اشیاء ختم ہونے والی ہیں',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward, color: Colors.white, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUdhaarSection(
    BuildContext context,
    AsyncValue<List<_UdhaarAlert>> value,
  ) {
    final alerts = value.asData?.value ?? const <_UdhaarAlert>[];
    final receivable = alerts
        .where((row) => !row.isPayable)
        .fold<int>(0, (sum, row) => sum + row.balancePaisa);
    final payable = alerts
        .where((row) => row.isPayable)
        .fold<int>(0, (sum, row) => sum + row.balancePaisa);
    final overdue =
        alerts
            .where((row) => row.daysUntilDue != null && row.daysUntilDue! < 0)
            .toList()
          ..sort((a, b) => a.daysUntilDue!.compareTo(b.daysUntilDue!));
    final upcoming =
        alerts
            .where(
              (row) =>
                  row.daysUntilDue != null &&
                  row.daysUntilDue! >= 0 &&
                  row.daysUntilDue! <= 7,
            )
            .toList()
          ..sort((a, b) => a.daysUntilDue!.compareTo(b.daysUntilDue!));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('Credit & Dues Overview', 'ادھار اور واجبات کا خلاصہ'),
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final gap = 12.0;
            final width = constraints.maxWidth >= 560
                ? (constraints.maxWidth - gap) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(
                  width: width,
                  child: _UdhaarBalanceCard(
                    label: t(
                      'Money to Receive',
                      'وصول ہونے والی رقم (گاہکوں سے ادھار)',
                    ),
                    value: value.isLoading
                        ? '…'
                        : value.hasError
                        ? '!'
                        : _moneyWithCurrency(
                            receivable,
                            widget.profile.currencyCode,
                            isUrdu,
                          ),
                    icon: Icons.call_received_outlined,
                    color: const Color(0xff16845b),
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _UdhaarBalanceCard(
                    label: t(
                      'Money to Pay',
                      'ادا کرنے والی رقم (سپلائرز کا ادھار)',
                    ),
                    value: value.isLoading
                        ? '…'
                        : value.hasError
                        ? '!'
                        : _moneyWithCurrency(
                            payable,
                            widget.profile.currencyCode,
                            isUrdu,
                          ),
                    icon: Icons.call_made_outlined,
                    color: const Color(0xffc64b48),
                  ),
                ),
              ],
            );
          },
        ),
        if (value.hasError)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              isUrdu
                  ? 'ادھار کی تفصیل لوڈ نہیں ہو سکی۔'
                  : 'Udhaar details could not be loaded.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (overdue.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xffffebee),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xffc62828)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t('Red Alert · Overdue', 'سرخ تنبیہ · تاریخ گزر گئی'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xffb71c1c),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                for (final row in overdue)
                  _UdhaarAlertCard(
                    alert: row,
                    profile: widget.profile,
                    isUrdu: isUrdu,
                    onTap: () => _showUdhaarDetails(context, row),
                  ),
              ],
            ),
          ),
        ],
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            t('Due in the next 7 days', 'اگلے ۷ دن میں واجب الادا'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final row in upcoming)
            _UdhaarAlertCard(
              alert: row,
              profile: widget.profile,
              isUrdu: isUrdu,
              onTap: () => _showUdhaarDetails(context, row),
            ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: OutlinedButton.icon(
            onPressed: value.hasValue
                ? () => _showDueCalendar(context, alerts)
                : null,
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(t('Due Calendar', 'تاریخوں کا کیلنڈر')),
          ),
        ),
      ],
    );
  }

  Future<void> _showUdhaarDetails(
    BuildContext context,
    _UdhaarAlert alert,
  ) => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(alert.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${t('Outstanding balance', 'باقی ادھار')}: '
            '${_moneyWithCurrency(alert.balancePaisa, widget.profile.currencyCode, isUrdu)}',
          ),
          const SizedBox(height: 6),
          Text(
            alert.dueDay == null
                ? t('No due date set', 'ادائیگی کی تاریخ مقرر نہیں')
                : '${t('Due date', 'ادائیگی کی تاریخ')}: ${_dueDateLabel(alert.dueDay!)}',
          ),
          const SizedBox(height: 16),
          UdhaarContactActions(
            name: alert.name,
            phone: alert.phone,
            balancePaisa: alert.balancePaisa,
            dueDate: alert.dueDay,
            businessName: widget.profile.name,
            isUrdu: isUrdu,
            isPayable: alert.isPayable,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(t('Close', 'بند کریں')),
        ),
      ],
    ),
  );

  Future<void> _showDueCalendar(
    BuildContext context,
    List<_UdhaarAlert> alerts,
  ) async {
    final dueRows = alerts.where((row) => row.dueDay != null).toList();
    if (dueRows.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(t('Due Calendar', 'تاریخوں کا کیلنڈر')),
          content: Text(
            t(
              'No dated balances are recorded.',
              'کسی ادھار کی تاریخ درج نہیں۔',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(t('Close', 'بند کریں')),
            ),
          ],
        ),
      );
      return;
    }

    var selectedDay = dueRows.first.dueDay!;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final selectedRows = dueRows
              .where((row) => row.dueDay == selectedDay)
              .toList();
          return AlertDialog(
            title: Text(t('Due Calendar', 'تاریخوں کا کیلنڈر')),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CalendarDatePicker(
                    initialDate: selectedDay,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    onDateChanged: (day) => setDialogState(
                      () => selectedDay = DateUtils.dateOnly(day),
                    ),
                  ),
                  Flexible(
                    child: selectedRows.isEmpty
                        ? Center(
                            child: Text(
                              t(
                                'No dues on this date.',
                                'اس تاریخ کو کوئی ادھار نہیں۔',
                              ),
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            children: [
                              for (final row in selectedRows)
                                _UdhaarAlertCard(
                                  alert: row,
                                  profile: widget.profile,
                                  isUrdu: isUrdu,
                                  onTap: () {
                                    Navigator.pop(dialogContext);
                                    _showUdhaarDetails(context, row);
                                  },
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(t('Close', 'بند کریں')),
              ),
            ],
          );
        },
      ),
    );
  }

  String _dueDateLabel(DateTime day) =>
      '${day.day.toString().padLeft(2, '0')}/'
      '${day.month.toString().padLeft(2, '0')}/${day.year}';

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

class _UdhaarBalanceCard extends StatelessWidget {
  const _UdhaarBalanceCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.12),
            foregroundColor: color,
            child: Icon(icon),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _UdhaarAlertCard extends StatelessWidget {
  const _UdhaarAlertCard({
    required this.alert,
    required this.profile,
    required this.isUrdu,
    required this.onTap,
  });

  final _UdhaarAlert alert;
  final LocalBusinessProfileData profile;
  final bool isUrdu;
  final VoidCallback onTap;

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  @override
  Widget build(BuildContext context) {
    final days = alert.daysUntilDue;
    final isOverdue = days != null && days < 0;
    final countdown = switch (days) {
      null => null,
      < 0 => isUrdu ? '${-days} دن گزر چکے' : '${-days} days overdue',
      0 => isUrdu ? 'آج تاریخ ہے' : 'Due today',
      _ => isUrdu ? '$days دن باقی' : '$days days left',
    };

    return Card(
      color: isOverdue ? const Color(0xfffff7f7) : null,
      margin: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          ListTile(
            onTap: onTap,
            leading: Icon(
              isOverdue ? Icons.warning_amber_rounded : Icons.event_available,
              color: isOverdue ? const Color(0xffb71c1c) : null,
            ),
            title: Text(alert.name),
            subtitle: Text(
              [
                if (alert.dueDay != null) _date(alert.dueDay!),
                if (countdown != null) countdown,
              ].join(' · '),
            ),
            trailing: Text(
              _moneyWithCurrency(
                alert.balancePaisa,
                profile.currencyCode,
                isUrdu,
              ),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: isOverdue ? const Color(0xffb71c1c) : null,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: UdhaarContactActions(
                name: alert.name,
                phone: alert.phone,
                balancePaisa: alert.balancePaisa,
                dueDate: alert.dueDay,
                businessName: profile.name,
                isUrdu: isUrdu,
                isPayable: alert.isPayable,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CashBankKpi extends StatelessWidget {
  const _CashBankKpi({
    super.key,
    required this.accounts,
    required this.repository,
    required this.currency,
    required this.label,
    required this.isUrdu,
  });

  final AsyncValue<List<FinancialAccount>> accounts;
  final FinancialRepository repository;
  final String currency;
  final String label;
  final bool isUrdu;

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
              ? _moneyWithCurrency(snapshot.data!, currency, isUrdu)
              : '…',
          errorDetails: isUrdu
              ? 'رقم لوڈ نہیں ہو سکی۔'
              : 'Could not load the account balance.',
        ),
      );
    },
    loading: () => _KpiCard(
      icon: Icons.account_balance_outlined,
      color: const Color(0xff3976ba),
      label: label,
      value: '…',
    ),
    error: (_, _) => _KpiCard(
      icon: Icons.account_balance_outlined,
      color: const Color(0xff3976ba),
      label: label,
      value: '!',
      errorDetails: isUrdu
          ? 'اکاؤنٹ لوڈ نہیں ہو سکا۔'
          : 'Could not load the account balance.',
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
    final lowStock =
        !product.isService &&
        widget.row.quantityMicros <= product.minimumStockMicros;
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
                  SmartProductIcon(
                    name: product.name,
                    category: product.category,
                    iconName: product.iconName,
                    size: 48,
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
                          '${widget.isUrdu ? 'فی یونٹ قیمت' : 'Unit price'} · ${_moneyWithCurrency(product.sellingPricePaisa, '', widget.isUrdu)}',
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
                      product.isService
                          ? (widget.isUrdu ? 'سروس' : 'Service')
                          : '${formatScaled(widget.row.quantityMicros, scaleDigits: 6)} ${product.baseUnit}',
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

String _moneyWithCurrency(int paisa, String currency, [bool isUrdu = false]) {
  final amount = formatScaled(paisa, scaleDigits: 2);
  if (isUrdu) {
    final label = currency.isEmpty || currency.toUpperCase() == 'PKR'
        ? 'روپے'
        : currency;
    return '$label $amount';
  }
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
              value: isUrdu && currency.toUpperCase() == 'PKR'
                  ? 'پاکستانی روپیہ'
                  : currency,
            ),
            _DefaultValue(
              label: isUrdu ? 'ٹائم زون' : 'Time zone',
              value: isUrdu && AppConfig.timeZone == 'Asia/Karachi'
                  ? 'کراچی، پاکستان'
                  : AppConfig.timeZone,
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
