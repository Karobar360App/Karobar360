import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/local_database.dart';
import '../core/localization/app_strings.dart';
import '../core/security/access_mode.dart';
import '../core/security/app_lock_service.dart';
import '../core/theme/app_theme.dart';
import '../features/customers/customers_page.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/payments/payments_page.dart';
import '../features/products/products_page.dart';
import '../features/purchases/purchase_repository.dart';
import '../features/purchases/purchases_page.dart';
import '../features/reports/reports_page.dart';
import '../features/sales/sales_page.dart';
import '../features/settings/business_profile_page.dart';
import '../features/settings/business_profile_repository.dart';
import '../features/suppliers/suppliers_page.dart';
import '../shared/widgets/business_identity_widgets.dart';
import 'command_spotlight.dart';

/// Ten independent shop screens, in sidebar order.
///
/// Each entry opens its own page directly. No entry wraps another screen in
/// tabs, and the sidebar index always equals the page index.
enum _SidebarSection {
  dashboard(Icons.space_dashboard_outlined, Icons.space_dashboard),
  quickCash(Icons.point_of_sale_outlined, Icons.point_of_sale),
  creditSales(Icons.request_quote_outlined, Icons.request_quote),
  customers(Icons.people_outline, Icons.people),
  receivePayment(Icons.payments_outlined, Icons.payments),
  stock(Icons.inventory_2_outlined, Icons.inventory_2),
  purchases(Icons.shopping_bag_outlined, Icons.shopping_bag),
  suppliers(Icons.local_shipping_outlined, Icons.local_shipping),
  reports(Icons.bar_chart_outlined, Icons.bar_chart),
  settings(Icons.settings_outlined, Icons.settings);

  const _SidebarSection(this.icon, this.selectedIcon);

  final IconData icon;
  final IconData selectedIcon;

  String title(bool isUrdu) => switch (this) {
    dashboard => isUrdu ? 'ڈیش بورڈ' : 'Dashboard',
    quickCash => isUrdu ? 'پی او ایس کاؤنٹر' : 'POS Counter',
    creditSales => isUrdu ? 'ادھار کھاتہ' : 'Credit Ledger',
    customers => isUrdu ? 'گاہک' : 'Credit Ledger',
    receivePayment => isUrdu ? 'وصولی' : 'Payments In',
    stock => isUrdu ? 'اسٹاک اور سامان' : 'Stock & Items',
    purchases => isUrdu ? 'خریداری' : 'Purchases',
    suppliers => isUrdu ? 'سپلائر' : 'Suppliers',
    reports => isUrdu ? 'رپورٹس اور ترتیبات' : 'Reports & Settings',
    settings => isUrdu ? 'رپورٹس اور ترتیبات' : 'Reports & Settings',
  };
}

/// Pro Mode adds the remaining screens. Simple Mode (the default) shows
/// only the six core everyday screens.
const _simpleSections = <_SidebarSection>[
  _SidebarSection.dashboard,
  _SidebarSection.quickCash,
  _SidebarSection.creditSales,
  _SidebarSection.receivePayment,
  _SidebarSection.stock,
  _SidebarSection.reports,
];

/// Bottom bar keeps the five most used screens.
const _primarySections = <_SidebarSection>[
  _SidebarSection.dashboard,
  _SidebarSection.quickCash,
  _SidebarSection.customers,
  _SidebarSection.stock,
  _SidebarSection.settings,
];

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
  bool _locked = false;
  bool _startQuickSale = false;
  bool _stockLowOnly = false;

  bool get _isUrdu => widget.locale.languageCode == 'ur';

  bool get _isHindi => widget.locale.languageCode == 'hi';

  String _t(String en, String ur, String hi) => _isUrdu
      ? ur
      : _isHindi
      ? hi
      : en;

  Future<void> _setProMode(bool value) async {
    ref.read(proModeProvider.notifier).set(value);
    await ref
        .read(businessProfileRepositoryProvider)
        .setShowProTools(widget.businessProfile.id, value);
  }

  void _selectDestination(int index) {
    setState(() {
      _selectedIndex = index;
      _stockLowOnly = false;
    });
  }

  void _openLowStockList() {
    setState(() {
      _selectedIndex = _SidebarSection.stock.index;
      _stockLowOnly = true;
    });
  }

  void _quickSaleLaunchHandled() {
    if (_startQuickSale) setState(() => _startQuickSale = false);
  }

  @override
  void initState() {
    super.initState();
    // Start unlocked. Only a saved manual lock, set by the Lock icon and
    // cleared on unlock, can show the PIN gate again. A rebuild or page reload
    // therefore never locks the shopkeeper out unexpectedly.
    _locked = BusinessProfileRepository.manualLocked(widget.businessProfile);
    // Restore the saved Owner / Cashier counter mode.
    ref
        .read(cashierModeProvider.notifier)
        .set(BusinessProfileRepository.cashierMode(widget.businessProfile));
    ref
        .read(proModeProvider.notifier)
        .set(BusinessProfileRepository.showProTools(widget.businessProfile));
    HardwareKeyboard.instance.addHandler(_onShortcut);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onShortcut);
    super.dispose();
  }

  bool _spotlightOpen = false;

  /// Global `Ctrl+K` / `Cmd+K` opens the command spotlight from any screen.
  bool _onShortcut(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed && !keyboard.isMetaPressed) return false;
    if (_spotlightOpen) return true;
    _spotlightOpen = true;
    _openSpotlight().whenComplete(() => _spotlightOpen = false);
    return true;
  }

  Future<void> _openSpotlight() => showCommandSpotlight(
    context,
    ref,
    isUrdu: _isUrdu,
    onNewCashBill: () => _selectDestination(_SidebarSection.quickCash.index),
    onNewUdhaar: () => _selectDestination(_SidebarSection.creditSales.index),
    onRecordWasooli: () =>
        _selectDestination(_SidebarSection.receivePayment.index),
    onGallaClosing: () => _selectDestination(_SidebarSection.reports.index),
    onOpenCustomers: () => _selectDestination(_SidebarSection.customers.index),
  );

  Future<void> _chooseAccessMode(LocalBusinessProfileData profile) async {
    final cashier = ref.read(cashierModeProvider);
    final target = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(_isUrdu ? 'کاؤنٹر موڈ منتخب کریں' : 'Choose Counter Mode'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: Text(_isUrdu ? 'مالک موڈ' : 'Owner Mode'),
              subtitle: Text(
                _isUrdu
                    ? 'منافع، لاگت، واپسی اور ترتیبات'
                    : 'Profit, cost, returns and settings',
              ),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(_isUrdu ? 'کیشیئر کاؤنٹر' : 'Cashier Counter Mode'),
              subtitle: Text(
                _isUrdu
                    ? 'بل، وصولی اور اسٹاک؛ منافع پوشیدہ'
                    : 'Bills, wasooli and stock; profit hidden',
              ),
            ),
          ),
        ],
      ),
    );
    if (target == null || target == cashier || !mounted) return;
    if (!target && BusinessProfileRepository.hasLocalPin(profile)) {
      final pin = await _requestOwnerPin();
      if (pin == null || !mounted) return;
      final valid = await ref
          .read(businessProfileRepositoryProvider)
          .verifyPin(profile, pin);
      if (!valid) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _isUrdu
                    ? 'پن درست نہیں۔ مالک موڈ نہیں کھلا۔'
                    : 'Incorrect PIN. Owner Mode stays locked.',
              ),
            ),
          );
        }
        return;
      }
    }
    ref.read(cashierModeProvider.notifier).set(target);
    await ref
        .read(businessProfileRepositoryProvider)
        .setCashierMode(profile.id, target);
  }

  Future<String?> _requestOwnerPin() async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_isUrdu ? 'مالک موڈ کھولیں' : 'Unlock Owner Mode'),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: true,
            onSubmitted: (value) => Navigator.pop(dialogContext, value),
            decoration: InputDecoration(
              labelText: _isUrdu ? 'مالک کا پن' : 'Owner PIN',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(_isUrdu ? 'کھولیں' : 'Unlock'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  void _lockNow(LocalBusinessProfileData profile) {
    setState(() => _locked = true);
    ref
        .read(businessProfileRepositoryProvider)
        .setManualLocked(profile.id, true);
  }

  void _unlockNow(LocalBusinessProfileData profile) {
    setState(() => _locked = false);
    ref
        .read(businessProfileRepositoryProvider)
        .setManualLocked(profile.id, false);
  }

  @override
  Widget build(BuildContext context) {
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
          onUnlocked: () => _unlockNow(businessProfile),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 760;
        final extendRail = constraints.maxWidth >= 1120;
        final proMode = ref.watch(proModeProvider);
        final visibleSections = proMode
            ? _SidebarSection.values
            : _simpleSections;
        final section = _SidebarSection.values[_selectedIndex];
        final primaryIndex = _primarySections.indexOf(section);
        final primarySelectionIndex = primaryIndex < 0 ? 0 : primaryIndex;

        return Scaffold(
          appBar: AppBar(
            title: section == _SidebarSection.dashboard
                ? VipBusinessHeader(
                    profile: businessProfile,
                    isUrdu: _isUrdu,
                    compact: true,
                  )
                : Text(
                    section.title(_isUrdu),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            titleSpacing: 16,
            actions: [
              if (MediaQuery.sizeOf(context).width >= 900)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: TextButton.icon(
                    onPressed: _openSpotlight,
                    style: TextButton.styleFrom(
                      backgroundColor: AppTheme.slateSunken,
                      side: const BorderSide(color: AppTheme.border),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 36),
                    ),
                    icon: const Icon(Icons.search, size: 18),
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_isUrdu ? 'تلاش' : 'Search'),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.obsidian,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: const Text(
                            'Ctrl K',
                            style: TextStyle(fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: _isUrdu ? 'تلاش (Ctrl+K)' : 'Search (Ctrl+K)',
                  onPressed: _openSpotlight,
                  icon: const Icon(Icons.search),
                ),
              // The mode label does not fit on a phone, so narrow screens
              // show only the icon with a tooltip.
              if (MediaQuery.sizeOf(context).width >= 520)
                TextButton.icon(
                  onPressed: () => _chooseAccessMode(businessProfile),
                  icon: Icon(
                    ref.watch(cashierModeProvider)
                        ? Icons.badge_outlined
                        : Icons.shield_outlined,
                    size: 18,
                  ),
                  label: Text(
                    ref.watch(cashierModeProvider)
                        ? (_isUrdu ? 'کیشیئر' : 'Cashier')
                        : (_isUrdu ? 'مالک' : 'Owner'),
                    style: const TextStyle(fontSize: 12),
                  ),
                )
              else
                IconButton(
                  tooltip: ref.watch(cashierModeProvider)
                      ? (_isUrdu ? 'کیشیئر موڈ' : 'Cashier Mode')
                      : (_isUrdu ? 'مالک موڈ' : 'Owner Mode'),
                  onPressed: () => _chooseAccessMode(businessProfile),
                  icon: Icon(
                    ref.watch(cashierModeProvider)
                        ? Icons.badge_outlined
                        : Icons.shield_outlined,
                  ),
                ),
              if (AppLockService.isEnabled(businessProfile))
                IconButton(
                  tooltip: _isUrdu ? 'لاک کریں' : 'Lock now',
                  onPressed: () => _lockNow(businessProfile),
                  icon: const Icon(Icons.lock_outline),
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
                  destinations: proMode
                      ? _SidebarSection.values
                      : _simpleSections,
                  showProTools: proMode,
                  onProToolsChanged: _setProMode,
                  isUrdu: _isUrdu,
                  isHindi: _isHindi,
                ),
          body: Row(
            children: [
              if (useRail) ...[
                NavigationRail(
                  extended: extendRail,
                  selectedIndex:
                      visibleSections.contains(
                        _SidebarSection.values[_selectedIndex],
                      )
                      ? visibleSections.indexOf(
                          _SidebarSection.values[_selectedIndex],
                        )
                      : 0,
                  onDestinationSelected: (index) =>
                      _selectDestination(visibleSections[index].index),
                  labelType: extendRail
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.selected,
                  trailing: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: extendRail
                        ? SizedBox(
                            width: 248,
                            child: SwitchListTile(
                              key: const Key('shell-pro-tools'),
                              dense: true,
                              title: Text(
                                _t(
                                  'Show All Pro Tools (Suppliers, Purchases, Audit Log)',
                                  'تمام پرو ٹولز دکھائیں',
                                  'सभी प्रो टूल दिखाओ',
                                ),
                                style: const TextStyle(fontSize: 12),
                              ),
                              value: proMode,
                              onChanged: _setProMode,
                            ),
                          )
                        : IconButton(
                            key: const Key('shell-pro-tools'),
                            tooltip: _t(
                              'Show All Pro Tools (Suppliers, Purchases, Audit Log)',
                              'تمام پرو ٹولز دکھائیں',
                              'सभी प्रो टूल दिखाओ',
                            ),
                            icon: Icon(
                              proMode
                                  ? Icons.construction
                                  : Icons.construction_outlined,
                            ),
                            onPressed: () => _setProMode(!proMode),
                          ),
                  ),
                  destinations: [
                    for (final destination in visibleSections)
                      NavigationRailDestination(
                        icon: _sectionIcon(
                          destination,
                          selected: false,
                          lowStockCount: lowStockCount,
                        ),
                        selectedIcon: _sectionIcon(
                          destination,
                          selected: true,
                          lowStockCount: lowStockCount,
                        ),
                        label: Text(destination.title(_isUrdu)),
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
                    key: ValueKey(section),
                    child: switch (section) {
                      _SidebarSection.dashboard => DashboardPage(
                        isUrdu: _isUrdu,
                        profile: businessProfile,
                        onOpenQuickCash: () =>
                            _selectDestination(_SidebarSection.quickCash.index),
                        onOpenCreditSale: () => _selectDestination(
                          _SidebarSection.creditSales.index,
                        ),
                        onOpenStock: () =>
                            _selectDestination(_SidebarSection.stock.index),
                        onOpenLowStock: _openLowStockList,
                      ),
                      _SidebarSection.quickCash => SalesPage(
                        isUrdu: _isUrdu,
                        initialMode: SaleEntryMode.cash,
                        startQuickSale: _startQuickSale,
                        onQuickSaleLaunchHandled: _quickSaleLaunchHandled,
                      ),
                      _SidebarSection.creditSales => SalesPage(
                        isUrdu: _isUrdu,
                        initialMode: SaleEntryMode.credit,
                      ),
                      _SidebarSection.receivePayment => PaymentsPage(
                        isUrdu: _isUrdu,
                      ),
                      _SidebarSection.customers => CustomersPage(
                        isUrdu: _isUrdu,
                      ),
                      _SidebarSection.stock => ProductsPage(
                        isUrdu: _isUrdu,
                        lowStockOnly: _stockLowOnly,
                      ),
                      _SidebarSection.purchases => PurchasesPage(
                        isUrdu: _isUrdu,
                      ),
                      _SidebarSection.suppliers => SuppliersPage(
                        isUrdu: _isUrdu,
                      ),
                      _SidebarSection.reports =>
                        ref.watch(cashierModeProvider)
                            ? _CashierLocked(
                                isUrdu: _isUrdu,
                                onUnlock: () =>
                                    _chooseAccessMode(businessProfile),
                              )
                            : ReportsPage(
                                isUrdu: _isUrdu,
                                onOpenSettings: () => _selectDestination(
                                  _SidebarSection.settings.index,
                                ),
                              ),
                      _SidebarSection.settings =>
                        ref.watch(cashierModeProvider)
                            ? _CashierLocked(
                                isUrdu: _isUrdu,
                                onUnlock: () =>
                                    _chooseAccessMode(businessProfile),
                              )
                            : BusinessProfilePage(isUrdu: _isUrdu),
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
                      _selectDestination(_primarySections[index].index),
                  destinations: [
                    for (final destination in _primarySections)
                      NavigationDestination(
                        icon: _sectionIcon(
                          destination,
                          selected: false,
                          lowStockCount: lowStockCount,
                        ),
                        selectedIcon: _sectionIcon(
                          destination,
                          selected: true,
                          lowStockCount: lowStockCount,
                        ),
                        label: _shortSectionLabel(destination, _isUrdu),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

String _shortSectionLabel(_SidebarSection section, bool isUrdu) =>
    switch (section) {
      _SidebarSection.dashboard => isUrdu ? 'ہوم' : 'Home',
      _SidebarSection.quickCash => isUrdu ? 'پی او ایس' : 'POS',
      _SidebarSection.creditSales => isUrdu ? 'ادھار' : 'Credit',
      _SidebarSection.customers => isUrdu ? 'گاہک' : 'Customers',
      _SidebarSection.receivePayment => isUrdu ? 'وصولی' : 'Payments',
      _SidebarSection.stock => isUrdu ? 'اسٹاک' : 'Stock',
      _SidebarSection.purchases => isUrdu ? 'خریداری' : 'Purchases',
      _SidebarSection.suppliers => isUrdu ? 'سپلائر' : 'Suppliers',
      _SidebarSection.reports => isUrdu ? 'رپورٹس' : 'Reports',
      _SidebarSection.settings => isUrdu ? 'ترتیبات' : 'Settings',
    };

/// Owner-only screens shown to the cashier as a clean locked panel.
class _CashierLocked extends StatelessWidget {
  const _CashierLocked({required this.isUrdu, required this.onUnlock});

  final bool isUrdu;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) => Center(
    child: Card(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 36, color: AppTheme.crimson),
              const SizedBox(height: 12),
              Text(
                isUrdu ? 'صرف مالک کے لیے' : 'Owner only',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                isUrdu
                    ? 'کیشیئر کاؤنٹر میں منافع، لاگت اور ترتیبات پوشیدہ ہیں۔'
                    : 'Cashier Counter Mode hides profit, cost and settings.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onUnlock,
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: Text(isUrdu ? 'مالک موڈ کھولیں' : 'Unlock Owner Mode'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _sectionIcon(
  _SidebarSection section, {
  required bool selected,
  required int lowStockCount,
}) {
  final icon = Icon(selected ? section.selectedIcon : section.icon);
  if (section != _SidebarSection.stock || lowStockCount <= 0) {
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
              ? 'فنگر پرنٹ، فیس یا پیٹرن سے کھولیں'
              : 'Unlock with Fingerprint / Face / Pattern',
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
    this.destinations = _SidebarSection.values,
    this.showProTools = true,
    this.onProToolsChanged,
    this.isUrdu = false,
    this.isHindi = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final LocalBusinessProfileData profile;
  final int lowStockCount;
  final List<_SidebarSection> destinations;
  final bool showProTools;
  final ValueChanged<bool>? onProToolsChanged;
  final bool isUrdu;
  final bool isHindi;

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
            for (final destination in destinations)
              _drawerDestination(
                context,
                destination,
                selectedIndex,
                onSelect,
                strings,
              ),
            const Divider(),
            SwitchListTile(
              key: const Key('drawer-pro-tools'),
              title: Text(
                isUrdu
                    ? 'تمام پرو ٹولز دکھائیں'
                    : isHindi
                    ? 'सभी प्रो टूल दिखाओ'
                    : 'Show All Pro Tools (Suppliers, Purchases, Audit Log)',
                style: const TextStyle(fontSize: 13),
              ),
              value: showProTools,
              onChanged: onProToolsChanged,
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerDestination(
    BuildContext context,
    _SidebarSection destination,
    int selectedIndex,
    ValueChanged<int> onSelect,
    AppStrings strings,
  ) => ListTile(
    minTileHeight: 48,
    selected: destination.index == selectedIndex,
    leading: _sectionIcon(
      destination,
      selected: destination.index == selectedIndex,
      lowStockCount: lowStockCount,
    ),
    title: Text(destination.title(strings.isUrdu)),
    onTap: () {
      onSelect(destination.index);
      Navigator.of(context).pop();
    },
  );
}
